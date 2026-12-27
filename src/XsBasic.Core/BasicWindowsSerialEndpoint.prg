USING System
USING System.Diagnostics
USING System.Runtime.InteropServices
USING System.Threading
USING Microsoft.Win32.SafeHandles
NAMESPACE XsBasic.Core

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicSerialDcb
    PUBLIC Length AS DWORD
    PUBLIC BaudRate AS DWORD
    PUBLIC Flags AS DWORD
    PUBLIC Reserved AS WORD
    PUBLIC XonLimit AS WORD
    PUBLIC XoffLimit AS WORD
    PUBLIC ByteSize AS BYTE
    PUBLIC Parity AS BYTE
    PUBLIC StopBits AS BYTE
    PUBLIC XonChar AS BYTE
    PUBLIC XoffChar AS BYTE
    PUBLIC ErrorChar AS BYTE
    PUBLIC EofChar AS BYTE
    PUBLIC EventChar AS BYTE
    PUBLIC Reserved2 AS WORD
END STRUCT

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicSerialTimeouts
    PUBLIC ReadInterval AS DWORD
    PUBLIC ReadMultiplier AS DWORD
    PUBLIC ReadConstant AS DWORD
    PUBLIC WriteMultiplier AS DWORD
    PUBLIC WriteConstant AS DWORD
END STRUCT

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicSerialStatus
    PUBLIC Flags AS DWORD
    PUBLIC InputCount AS DWORD
    PUBLIC OutputCount AS DWORD
END STRUCT

// Only an explicitly configured COMn name can reach this adapter. Finite
// native I/O waits leave cancellation and BASIC timeouts under session control.
INTERNAL SEALED CLASS BasicWindowsSerialEndpoint IMPLEMENTS IBasicSerialEndpoint, IBasicSerialReceiveControl
    PRIVATE INITONLY _handle AS SafeFileHandle
    PRIVATE INITONLY _settings AS BasicSerialSettings
    PRIVATE INITONLY _capacity AS INT
    PRIVATE INITONLY _byte := BYTE[]{1} AS BYTE[]
    PRIVATE INITONLY _faults := BasicSerialReceiveFaults{} AS BasicSerialReceiveFaults

    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,SetLastError := TRUE,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD CreateFileW(name AS STRING, accessMask AS DWORD, shareMask AS DWORD, security AS IntPtr, creation AS DWORD, flags AS DWORD, templateHandle AS IntPtr) AS SafeFileHandle
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetCommState(handle AS SafeFileHandle, config REF BasicSerialDcb) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD SetCommState(handle AS SafeFileHandle, config REF BasicSerialDcb) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD SetupComm(handle AS SafeFileHandle, receiveSize AS DWORD, transmitSize AS DWORD) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD SetCommTimeouts(handle AS SafeFileHandle, timeouts REF BasicSerialTimeouts) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD ClearCommError(handle AS SafeFileHandle, errors OUT DWORD, status OUT BasicSerialStatus) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetCommModemStatus(handle AS SafeFileHandle, status OUT DWORD) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD ReadFile(handle AS SafeFileHandle, buffer AS BYTE[], count AS DWORD, actual OUT DWORD, overlapped AS IntPtr) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD WriteFile(handle AS SafeFileHandle, buffer AS BYTE[], count AS DWORD, actual OUT DWORD, overlapped AS IntPtr) AS LOGIC

    INTERNAL CONSTRUCTOR(portName AS STRING, settings AS BasicSerialSettings, capacity AS INT)
        IF !OperatingSystem.IsWindows()
            THROW BasicRuntimeException{68}
        ENDIF
        _settings := settings
        _capacity := capacity
        _handle := CreateFileW("\\.\"+portName,0xC0000000U,0,IntPtr.Zero,3,0,IntPtr.Zero)
        IF _handle:IsInvalid
            VAR errorNumber := Marshal.GetLastWin32Error()
            _handle:Dispose()
            THROW BasicRuntimeException{IIF(errorNumber == 5 .OR. errorNumber == 32,70,68)}
        ENDIF
        TRY
            VAR config := BasicSerialDcb{}
            config:Length := (DWORD)Marshal.SizeOf<BasicSerialDcb>()
            Check(GetCommState(_handle,REF config))
            config:BaudRate := (DWORD)settings:BaudRate
            config:ByteSize := (BYTE)settings:DataBits
            config:Parity := (BYTE)"NOEMS":IndexOf(settings:Parity)
            config:StopBits := (BYTE)IIF(settings:StopBits == 2,2,IIF(settings:StopBits == 1.5,1,0))
            // Binary I/O, DTR enabled, explicit parity and RTS semantics.
            config:Flags := (DWORD)(1 | 16 | IIF(settings:ParityCheck,2,0) | IIF(settings:CtsTimeout > 0,4,0) | IIF(settings:DsrTimeout > 0,8,0) | IIF(settings:SuppressRts,0,4096))
            Check(SetCommState(_handle,REF config))
            Check(SetupComm(_handle,(DWORD)capacity,128))
            VAR timeouts := BasicSerialTimeouts{}
            timeouts:ReadInterval := UInt32.MaxValue
            timeouts:WriteConstant := 50
            Check(SetCommTimeouts(_handle,REF timeouts))
        CATCH
            _handle:Dispose()
            THROW
        END TRY
    END CONSTRUCTOR

    PUBLIC PROPERTY AvailableBytes AS INT
        GET
            RETURN (INT)Math.Min((INT64)_capacity,PollReceiveStatus())
        END GET
    END PROPERTY

    PRIVATE METHOD PollReceiveStatus() AS INT64
        // ClearCommError consumes the native flags even when a BASIC LOC
        // query or COM event poll only needs the queue count. Keep those
        // faults until a BASIC read can report them.
        Check(ClearCommError(_handle,OUT VAR errors,OUT VAR status))
        VAR lineFault := (errors & 26) != 0 .OR. (_settings:ParityCheck .AND. (errors & 4) != 0)
        _faults:Observe(status:InputCount,_capacity,(errors & 1) != 0,lineFault)
        RETURN status:InputCount
    END METHOD

    PUBLIC METHOD CheckReceiveFaults() AS VOID
        PollReceiveStatus()
        _faults:CheckInput()
    END METHOD

    PUBLIC PROPERTY ModemStatus AS BYTE
        GET
            Check(GetCommModemStatus(_handle,OUT VAR status))
            RETURN (BYTE)(status & 240)
        END GET
    END PROPERTY

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        RETURN ReadReceivedByte(cancellation,TRUE)
    END METHOD

    PUBLIC METHOD ReadPortByte(cancellation AS CancellationToken) AS INT
        RETURN ReadReceivedByte(cancellation,FALSE)
    END METHOD

    PRIVATE METHOD ReadReceivedByte(cancellation AS CancellationToken, reportFaults AS LOGIC) AS INT
        WaitForModem(32,_settings:DsrTimeout,cancellation)
        WaitForModem(128,_settings:CarrierTimeout,cancellation)
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            VAR available := PollReceiveStatus()
            IF reportFaults
                _faults:CheckInput()
            ENDIF
            IF available > 0
                Check(ReadFile(_handle,_byte,1,OUT VAR actual,IntPtr.Zero))
                IF actual == 1
                    _faults:Observe(available-1,_capacity)
                    RETURN _byte[0]
                ENDIF
            ENDIF
            cancellation:WaitHandle:WaitOne(10)
        ENDDO
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        WaitForModem(16,_settings:CtsTimeout,cancellation)
        WaitForModem(32,_settings:DsrTimeout,cancellation)
        WaitForModem(128,_settings:CarrierTimeout,cancellation)
        _byte[0] := character
        VAR elapsed := Stopwatch.StartNew()
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            Check(WriteFile(_handle,_byte,1,OUT VAR actual,IntPtr.Zero))
            IF actual == 1
                RETURN
            ENDIF
            IF elapsed:ElapsedMilliseconds >= Math.Max(1000,_settings:CtsTimeout)
                THROW BasicRuntimeException{24}
            ENDIF
        ENDDO
    END METHOD

    PRIVATE METHOD WaitForModem(mask AS INT, timeout AS INT, cancellation AS CancellationToken) AS VOID
        IF timeout == 0
            RETURN
        ENDIF
        VAR elapsed := Stopwatch.StartNew()
        DO WHILE (ModemStatus & mask) == 0
            cancellation.ThrowIfCancellationRequested()
            IF elapsed:ElapsedMilliseconds >= timeout
                THROW BasicRuntimeException{24}
            ENDIF
            cancellation:WaitHandle:WaitOne(10)
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD Check(succeeded AS LOGIC) AS VOID
        IF !succeeded
            VAR errorNumber := Marshal.GetLastWin32Error()
            SWITCH errorNumber
            CASE 121
            CASE 1460
                THROW BasicRuntimeException{24}
            CASE 21
            CASE 1167
                THROW BasicRuntimeException{25}
            END SWITCH
            THROW BasicRuntimeException{57}
        ENDIF
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        _handle:Dispose()
    END METHOD
END CLASS
