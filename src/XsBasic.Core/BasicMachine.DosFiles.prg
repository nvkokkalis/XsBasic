USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// DOS handles have their own binary positions, while using the same disk
// leases, sharing modes, range locks and device connections as BASIC files.
INTERNAL SEALED CLASS BasicMachineHandle IMPLEMENTS IDisposable
    PRIVATE _ownedSerial AS BasicSerialConnection?
    INTERNAL PROPERTY Spec AS BasicFileSpec AUTO GET
    INTERNAL PROPERTY GrantedAccess AS FileAccess AUTO GET
    INTERNAL PROPERTY Disk AS BasicDiskHandle? AUTO GET
    INTERNAL PROPERTY StandardStream AS LOGIC AUTO GET
    INTERNAL PROPERTY Position AS INT64 AUTO GET SET
    INTERNAL PROPERTY PendingScan AS INT AUTO GET SET := -1

    INTERNAL CONSTRUCTOR(spec AS BasicFileSpec, requestedAccess AS FileAccess, disk := NULL AS BasicDiskHandle?, standardStream := FALSE AS LOGIC)
        SELF:Spec := spec
        SELF:GrantedAccess := requestedAccess
        SELF:Disk := disk
        SELF:StandardStream := standardStream
    END CONSTRUCTOR

    INTERNAL METHOD GetSerial(runtime AS BasicRuntime) AS BasicSerialConnection
        VAR number := (INT)Spec:Device-(INT)BasicFileDevice.Serial1+1
        VAR connection := runtime:Peripherals:Serial:Connection(number)
        IF connection == NULL
            connection := runtime:Peripherals:Serial:Open(number,Spec:DeviceOptions)
            _ownedSerial := connection
        ENDIF
        RETURN connection
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        TRY
            Disk?:Dispose()
        FINALLY
            _ownedSerial?:Dispose()
            _ownedSerial := NULL
        END TRY
    END METHOD
END CLASS

INTERNAL SEALED PARTIAL CLASS BasicMachine
    PRIVATE CONST DosHandleCount := 20 AS INT
    PRIVATE INITONLY _dosHandles := Dictionary<INT,BasicMachineHandle>{} AS Dictionary<INT,BasicMachineHandle>

    PRIVATE METHOD InitializeDosHandles() AS VOID
        _dosHandles[0] := BasicMachineHandle{BasicFileSpec{BasicFileDevice.Keyboard},FileAccess.Read,standardStream := TRUE}
        _dosHandles[1] := BasicMachineHandle{BasicFileSpec{BasicFileDevice.ConsoleOutput},FileAccess.Write,standardStream := TRUE}
        _dosHandles[2] := BasicMachineHandle{BasicFileSpec{BasicFileDevice.ConsoleOutput},FileAccess.Write}
        _dosHandles[3] := BasicMachineHandle{BasicFileSpec{BasicFileDevice.Serial1},FileAccess.ReadWrite}
        _dosHandles[4] := BasicMachineHandle{BasicFileSpec{BasicFileDevice.Printer1},FileAccess.Write}
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        LOCAL failure := NULL AS Exception?
        FOREACH handle AS BasicMachineHandle IN _dosHandles:Values
            TRY
                handle:Dispose()
            CATCH ex AS Exception WHEN ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS BasicRuntimeException
                failure := failure ?? ex
            END TRY
        NEXT
        _dosHandles:Clear()
        IF failure != NULL
            THROW failure
        ENDIF
    END METHOD

    PRIVATE METHOD FreeDosHandle() AS INT
        FOR VAR number := 0 UPTO DosHandleCount-1
            IF !_dosHandles:ContainsKey(number)
                RETURN number
            ENDIF
        NEXT
        THROW BasicRuntimeException{67}
    END METHOD

    PRIVATE METHOD DosHandle(number AS INT) AS BasicMachineHandle
        IF !_dosHandles:TryGetValue(number,OUT VAR handle)
            THROW BasicRuntimeException{52}
        ENDIF
        _runtime:DosErrors:Begin(handle:Spec)
        RETURN handle
    END METHOD

    PRIVATE STATIC METHOD RequireDosAccess(handle AS BasicMachineHandle, requestedAccess AS FileAccess) AS VOID
        IF (handle:GrantedAccess & requestedAccess) != requestedAccess
            THROW BasicRuntimeException{70}
        ENDIF
    END METHOD

    PRIVATE METHOD DosOpen(processor AS Basic8086, createFile AS LOGIC, cancellation AS CancellationToken) AS VOID
        VAR number := FreeDosHandle()
        VAR requestedAccess := FileAccess.ReadWrite
        VAR sharing := BasicFileSharing.Compatibility
        IF createFile
            // Directory and volume-label attributes are not regular files.
            IF (processor:CX & ~0x27) != 0
                THROW BasicRuntimeException{70}
            ENDIF
        ELSE
            VAR accessBits := processor:AL & 7
            VAR shareBits := (processor:AL >> 4) & 7
            IF accessBits > 2 .OR. shareBits > 4 .OR. (processor:AL & 8) != 0
                THROW _runtime:DosErrors:Record(54,12,7,4)
            ENDIF
            requestedAccess := (FileAccess)(accessBits+1)
            sharing := (BasicFileSharing)(shareBits-1)
        ENDIF
        VAR pathName := _runtime:CodePage:Decode(ReadTerminated(processor,processor:DS,processor:DX,0,260,64,cancellation))
        VAR mode := IIF(createFile,BasicFileMode.Output,IIF(requestedAccess == FileAccess.Read,BasicFileMode.@@Input,BasicFileMode.Random))
        VAR spec := _runtime:Files:FileSystem:Resolve(pathName,mode)
        _runtime:DosErrors:Begin(spec)
        LOCAL disk := NULL AS BasicDiskHandle?
        LOCAL handle := NULL AS BasicMachineHandle?
        TRY
            IF spec:Device == BasicFileDevice.Disk
                // DOS OPEN must never create a missing file, even when
                // it requests write access. CREATE explicitly truncates.
                disk := BasicDiskHandle.Open(_runtime:Files,spec:HostPath,mode,requestedAccess,sharing,IIF(createFile,FileMode.Create,FileMode.Open))
                IF createFile
                    // DOS and Windows use the same low attribute bits
                    // for read-only, hidden, system and archive.
                    File.SetAttributes(spec:HostPath,(FileAttributes)(processor:CX | 0x20))
                ENDIF
            ELSEIF spec:Device == BasicFileDevice.CustomDevice
                THROW _runtime:DosErrors:Record(54,1,7,4)
            ENDIF
            handle := BasicMachineHandle{spec,requestedAccess,disk}
            IF spec:Device == BasicFileDevice.Serial1 .OR. spec:Device == BasicFileDevice.Serial2
                handle:GetSerial(_runtime)
            ENDIF
            _dosHandles:Add(number,handle)
            processor:AX := number
        CATCH ex AS BasicRuntimeException
            handle?:Dispose()
            IF handle == NULL
                disk?:Dispose()
            ENDIF
            IF ex:Code == 70 .AND. spec:Device == BasicFileDevice.Disk
                THROW _runtime:DosErrors:Record(70,32,10,2)
            ENDIF
            THROW
        CATCH
            handle?:Dispose()
            IF handle == NULL
                disk?:Dispose()
            ENDIF
            THROW
        END TRY
    END METHOD

    PRIVATE METHOD DosClose(number AS INT) AS VOID
        VAR handle := DosHandle(number)
        _dosHandles:Remove(number)
        handle:Dispose()
    END METHOD

    PRIVATE METHOD ReadDosCharacter(handle AS BasicMachineHandle, blocking AS LOGIC, consume AS LOGIC, cancellation AS CancellationToken) AS INT
        RequireDosAccess(handle,FileAccess.Read)
        cancellation.ThrowIfCancellationRequested()
        IF handle:Disk != NULL
            VAR bytes := BYTE[]{1}
            IF handle:Disk:ReadAt(handle:Position,bytes,0,1) == 0
                RETURN -1
            ENDIF
            IF consume
                handle:Position++
            ENDIF
            RETURN (INT)bytes[0]
        ENDIF
        SWITCH handle:Spec:Device
        CASE BasicFileDevice.Keyboard
        CASE BasicFileDevice.Screen
        CASE BasicFileDevice.ConsoleOutput
            IF handle:PendingScan >= 0
                VAR scan := handle:PendingScan
                IF consume
                    handle:PendingScan := -1
                ENDIF
                RETURN scan
            ENDIF
            VAR key := _runtime:Terminal:ReadMachineKey(blocking,consume,handle:StandardStream,cancellation)
            IF key == NULL
                RETURN -1
            ENDIF
            IF key:IsExtended
                IF consume
                    handle:PendingScan := key:ExtendedCode
                ENDIF
                RETURN 0
            ENDIF
            RETURN key:CharacterCode
        CASE BasicFileDevice.NullDevice
            RETURN -1
        CASE BasicFileDevice.Serial1
        CASE BasicFileDevice.Serial2
            VAR connection := handle:GetSerial(_runtime)
            IF !blocking .AND. connection:AvailableBytes == 0
                RETURN -1
            ENDIF
            IF !consume
                RETURN IIF(connection:AvailableBytes > 0,0,-1)
            ENDIF
            RETURN connection:ReadByte(cancellation)
        OTHERWISE
            THROW BasicRuntimeException{70}
        END SWITCH
    END METHOD

    PRIVATE METHOD DosRead(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        VAR handle := DosHandle(processor:BX)
        RequireDosAccess(handle,FileAccess.Read)
        VAR buffer := BYTE[]{processor:CX}
        LOCAL amount := 0 AS INT
        cancellation.ThrowIfCancellationRequested()
        IF handle:Disk != NULL
            amount := handle:Disk:ReadAt(handle:Position,buffer,0,buffer:Length)
            handle:Position += amount
        ELSE
            DO WHILE amount < buffer:Length
                VAR character := ReadDosCharacter(handle,TRUE,TRUE,cancellation)
                IF character < 0
                    EXIT
                ENDIF
                buffer[amount] := (BYTE)character
                amount++
            ENDDO
        ENDIF
        FOR VAR index := 0 UPTO amount-1
            cancellation.ThrowIfCancellationRequested()
            processor:WriteByte(processor:DS,processor:DX+index,buffer[index])
        NEXT
        processor:AX := amount
    END METHOD

    PRIVATE METHOD WriteDosHandle(number AS INT, bytes AS BYTE[], cancellation AS CancellationToken, truncate := FALSE AS LOGIC) AS VOID
        VAR handle := DosHandle(number)
        RequireDosAccess(handle,FileAccess.Write)
        cancellation.ThrowIfCancellationRequested()
        IF handle:Disk != NULL
            IF bytes:Length == 0 .AND. truncate
                handle:Disk:SetLength(handle:Position)
            ELSEIF bytes:Length > 0
                handle:Disk:WriteAt(handle:Position,bytes,0,bytes:Length)
                handle:Position += bytes:Length
            ENDIF
            RETURN
        ENDIF
        SWITCH handle:Spec:Device
        CASE BasicFileDevice.Keyboard
        CASE BasicFileDevice.Screen
        CASE BasicFileDevice.ConsoleOutput
            // A long DOS write to a graphics display can render many
            // glyphs. Bound each terminal update to keep cancellation
            // and presentation responsive during the transfer.
            FOR VAR index := 0 UPTO bytes:Length-1 STEP 512
                cancellation.ThrowIfCancellationRequested()
                VAR length := Math.Min(512,bytes:Length-index)
                VAR chunk := BYTE[]{length}
                Array.Copy(bytes,index,chunk,0,length)
                IF handle:StandardStream
                    _runtime:Terminal:WriteMachineConsole(chunk)
                ELSE
                    _runtime:Terminal:WriteRawConsole(chunk)
                ENDIF
            NEXT
        CASE BasicFileDevice.NullDevice
            NOP
        CASE BasicFileDevice.Printer1
        CASE BasicFileDevice.Printer2
        CASE BasicFileDevice.Printer3
            VAR printer := _runtime:Printers:GetPort((INT)handle:Spec:Device-(INT)BasicFileDevice.Printer1+1)
            FOREACH character AS BYTE IN bytes
                cancellation.ThrowIfCancellationRequested()
                printer:WriteFileByte(character,255,TRUE,FALSE)
            NEXT
        CASE BasicFileDevice.Serial1
        CASE BasicFileDevice.Serial2
            VAR connection := handle:GetSerial(_runtime)
            FOREACH character AS BYTE IN bytes
                cancellation.ThrowIfCancellationRequested()
                connection:WriteByte(character,cancellation)
            NEXT
        OTHERWISE
            THROW BasicRuntimeException{70}
        END SWITCH
    END METHOD

    PRIVATE METHOD DosWrite(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        VAR bytes := BYTE[]{processor:CX}
        FOR VAR index := 0 UPTO bytes:Length-1
            cancellation.ThrowIfCancellationRequested()
            bytes[index] := (BYTE)processor:ReadByte(processor:DS,processor:DX+index)
        NEXT
        WriteDosHandle(processor:BX,bytes,cancellation,TRUE)
        processor:AX := bytes:Length
    END METHOD

    PRIVATE METHOD DosSeek(processor AS Basic8086) AS VOID
        VAR handle := DosHandle(processor:BX)
        IF handle:Disk == NULL .OR. processor:AL > 2
            THROW _runtime:DosErrors:Record(54,1,7,4)
        ENDIF
        VAR displacement := ((INT64)processor:CX << 16) | processor:DX
        IF displacement >= (INT64)2147483648
            displacement -= (INT64)4294967296
        ENDIF
        LOCAL basePosition := 0 AS INT64
        SWITCH processor:AL
        CASE 1
            basePosition := handle:Position
        CASE 2
            basePosition := handle:Disk:Length
        END SWITCH
        VAR position := basePosition+displacement
        IF position < 0 .OR. position > (INT64)4294967295
            THROW _runtime:DosErrors:Record(63,25,7,4)
        ENDIF
        handle:Position := position
        processor:AX := (INT)(position & 0xFFFF)
        processor:DX := (INT)(position >> 16)
    END METHOD

    PRIVATE STATIC METHOD ReadTerminated(processor AS Basic8086, segmentValue AS INT, address AS INT, delimiter AS INT, maximum AS INT, errorCode AS INT, cancellation AS CancellationToken) AS BYTE[]
        VAR bytes := List<BYTE>{}
        FOR VAR index := 0 UPTO maximum-1
            cancellation.ThrowIfCancellationRequested()
            VAR character := processor:ReadByte(segmentValue,address+index)
            IF character == delimiter
                RETURN bytes:ToArray()
            ENDIF
            bytes:Add((BYTE)character)
        NEXT
        THROW BasicRuntimeException{errorCode}
    END METHOD
END CLASS
