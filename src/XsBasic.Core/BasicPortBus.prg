USING System
USING System.Threading
NAMESPACE XsBasic.Core

// All guest I/O and the related BIOS fields route to session-owned devices.
// Ports outside the modeled hardware continue through the video dispatcher.
INTERNAL SEALED CLASS BasicPortBus
    PRIVATE INITONLY _keyboard AS BasicKeyboardDevice
    PRIVATE INITONLY _video AS BasicVideoPorts
    PRIVATE INITONLY _clock AS BasicClock
    PRIVATE INITONLY _timer AS BasicTimerPorts
    PRIVATE INITONLY _game AS BasicGamePort
    PRIVATE INITONLY _serial AS BasicUartRegisters[]
    PRIVATE INITONLY _printers AS BasicParallelPort[]

    INTERNAL CONSTRUCTOR(terminal AS BasicTextTerminal, peripherals AS BasicPeripheralServices, printers AS BasicPrinters, errors AS BasicDosErrors, source AS TimeProvider)
        _keyboard := terminal:Keyboard
        _video := terminal:Video:Ports
        _clock := peripherals:Clock
        _timer := BasicTimerPorts{source,peripherals:Sound}
        _game := BasicGamePort{source,peripherals}
        _serial := <BasicUartRegisters>{BasicUartRegisters{peripherals:Serial,1,0x3F8},BasicUartRegisters{peripherals:Serial,2,0x2F8}}
        // The monochrome display adapter includes a parallel interface.
        VAR addresses := IIF(terminal:Video:Mode:Profile:Adapter == BasicVideoAdapter.Mda,<INT>{0x3BC,0x378,0x278},<INT>{0x378,0x278,0x3BC})
        _printers := BasicParallelPort[]{addresses:Length}
        FOR VAR index := 0 UPTO addresses:Length-1
            _printers[index] := BasicParallelPort{printers:GetPort(index+1),errors,index+1,addresses[index]}
        NEXT
    END CONSTRUCTOR

    PRIVATE STATIC METHOD TimerPort(port AS INT) AS LOGIC
        RETURN (port >= 0x40 .AND. port <= 0x43) .OR. port == 0x61 .OR. port == 0x62
    END METHOD

    INTERNAL METHOD Read(port AS INT, cancellation AS CancellationToken) AS INT
        cancellation.ThrowIfCancellationRequested()
        IF port == 0x60
            RETURN _keyboard:ReadScanCode(cancellation)
        ELSEIF port == BasicGamePort.Address
            RETURN _game:Read()
        ELSEIF TimerPort(port)
            RETURN _timer:Read(port)
        ENDIF
        FOREACH uart AS BasicUartRegisters IN _serial
            IF uart:Contains(port)
                RETURN uart:Read(port,cancellation)
            ENDIF
        NEXT
        FOREACH printer AS BasicParallelPort IN _printers
            IF printer:Contains(port)
                RETURN printer:Read(port)
            ENDIF
        NEXT
        RETURN _video:Read(port)
    END METHOD

    INTERNAL METHOD Write(port AS INT, value AS BYTE, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        IF port == BasicGamePort.Address
            _game:Trigger()
            RETURN
        ELSEIF TimerPort(port)
            _timer:Write(port,value)
            RETURN
        ENDIF
        FOREACH uart AS BasicUartRegisters IN _serial
            IF uart:Contains(port)
                uart:Write(port,value,cancellation)
                RETURN
            ENDIF
        NEXT
        FOREACH printer AS BasicParallelPort IN _printers
            IF printer:Contains(port)
                printer:Write(port,value)
                RETURN
            ENDIF
        NEXT
        _video:Write(port,value)
    END METHOD

    INTERNAL METHOD InitializeBiosConfiguration(ram AS BYTE[], initialMode AS BasicDisplayMode) AS VOID
        // The equipment list, port addresses and memory size are ordinary
        // BIOS data RAM, initialized from the installed virtual hardware.
        LOCAL serialCount := 0 AS INT
        FOR VAR index := 0 UPTO _serial:Length-1
            IF _serial[index]:Present
                BasicValueBytes.WriteWord(ram,0x400+index*2,_serial[index]:BaseAddress)
                serialCount++
            ENDIF
        NEXT
        FOR VAR index := 0 UPTO _printers:Length-1
            BasicValueBytes.WriteWord(ram,0x408+index*2,_printers[index]:BaseAddress)
        NEXT
        VAR displayBits := IIF(initialMode:Profile:IsMonochrome,0x30,IIF(initialMode:Columns == 40,0x10,0x20))
        VAR deviceBits := (_printers:Length << 6) | 16 | (serialCount << 1)
        BasicValueBytes.WriteWord(ram,0x410,displayBits | (deviceBits << 8))
        BasicValueBytes.WriteWord(ram,0x413,ram:Length/1024)
        BasicValueBytes.WriteWord(ram,0x480,BasicKeyboardBuffer.BufferOffset)
        BasicValueBytes.WriteWord(ram,0x482,BasicKeyboardBuffer.BufferEnd)
    END METHOD

    INTERNAL METHOD TryReadBiosByte(address AS INT, cancellation AS CancellationToken, value OUT BYTE) AS LOGIC
        RETURN _keyboard:TryReadBiosByte(address,cancellation,OUT value) .OR. _clock:TryReadBiosByte(address,OUT value)
    END METHOD

    INTERNAL METHOD TryWriteBiosByte(address AS INT, value AS BYTE, cancellation AS CancellationToken) AS LOGIC
        RETURN _keyboard:TryWriteBiosByte(address,value,cancellation) .OR. _clock:TryWriteBiosByte(address,value)
    END METHOD
END CLASS
