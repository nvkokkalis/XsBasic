USING System.Threading
NAMESPACE XsBasic.Core

// The guest address space is session-owned. Segment arithmetic wraps at the
// 8086's 20-bit physical address and block offsets wrap at sixteen bits.
INTERNAL SEALED CLASS BasicGuestMemory
    PRIVATE CONST RamEnd := 0xA0000 AS INT
    PRIVATE CONST BiosDataStart := 0x400 AS INT
    PRIVATE CONST BiosDataEnd := 0x500 AS INT
    PRIVATE CONST DataBase := BasicDataSegment.DefaultSegment*16 AS INT
    PRIVATE CONST DataEnd := DataBase+65536 AS INT
    PRIVATE INITONLY _variables AS BasicVariables
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE INITONLY _ports AS BasicPortBus
    PRIVATE INITONLY _ram := BYTE[]{RamEnd} AS BYTE[]
    PUBLIC PROPERTY Segment AS INT AUTO GET SET := BasicDataSegment.DefaultSegment
    PUBLIC PROPERTY ProgramDirty AS LOGIC AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, video AS BasicVideoState, ports AS BasicPortBus)
        _variables := variables
        _video := video
        _ports := ports
        _ports:InitializeBiosConfiguration(_ram,video:Mode)
    END CONSTRUCTOR

    PUBLIC METHOD AcceptProgram() AS VOID
        ProgramDirty := FALSE
    END METHOD

    PRIVATE STATIC METHOD PhysicalAddress(segmentValue AS INT, offset AS INT) AS INT
        RETURN ((segmentValue << 4)+(offset & 65535)) & 0xFFFFF
    END METHOD

    PUBLIC METHOD ReadByte(segmentValue AS INT, offset AS INT, cancellation AS CancellationToken) AS BYTE
        RETURN ReadPhysicalByte(PhysicalAddress(segmentValue,offset),cancellation)
    END METHOD

    INTERNAL METHOD ReadPhysicalByte(address AS INT, cancellation AS CancellationToken) AS BYTE
        address := address & 0xFFFFF
        VAR dataOffset := address-DataBase
        IF dataOffset >= 0 .AND. dataOffset < 65536
            RETURN _variables:Memory:Bytes[dataOffset]
        ENDIF
        // All device-owned conventional-memory bytes are in the BIOS
        // data area. The video apertures and font ROM start above RAM.
        IF address < RamEnd .AND. (address < BiosDataStart .OR. address >= BiosDataEnd)
            RETURN _ram[address]
        ENDIF
        LOCAL value AS BYTE
        IF (address < BiosDataEnd .AND. _ports:TryReadBiosByte(address,cancellation,OUT value)) .OR. ;
            _video:TryReadGuestByte(address,OUT value)
            RETURN value
        ENDIF
        RETURN IIF(address < _ram:Length,_ram[address],(BYTE)0)
    END METHOD

    PUBLIC METHOD WriteByte(segmentValue AS INT, offset AS INT, value AS BYTE, cancellation AS CancellationToken) AS VOID
        WritePhysicalByte(PhysicalAddress(segmentValue,offset),value,cancellation)
    END METHOD

    INTERNAL METHOD WritePhysicalByte(address AS INT, value AS BYTE, cancellation AS CancellationToken) AS VOID
        address := address & 0xFFFFF
        VAR dataOffset := address-DataBase
        IF dataOffset >= 0 .AND. dataOffset < 65536
            _variables:Memory:Bytes[dataOffset] := value
            IF dataOffset >= _variables:Memory:ProgramOrigin .AND. dataOffset < _variables:Memory:ProgramEnd
                ProgramDirty := TRUE
            ENDIF
            _variables:MemoryWritten(dataOffset)
        ELSEIF address < RamEnd .AND. (address < BiosDataStart .OR. address >= BiosDataEnd)
            _ram[address] := value
        ELSEIF (address < BiosDataEnd .AND. _ports:TryWriteBiosByte(address,value,cancellation)) .OR. ;
            _video:TryWriteGuestByte(address,value)
            RETURN
        ELSEIF address < _ram:Length
            _ram[address] := value
        ENDIF
    END METHOD

    // The CPU supplies two already-wrapped physical addresses.
    // Both endpoints of an adjacent word must lie in the same ordinary
    // RAM range. A data-segment write must still notify the BASIC tables,
    // and device accesses must retain their individual byte side effects.
    PRIVATE STATIC METHOD IsPlainRamWord(address AS INT) AS LOGIC
        RETURN address < BiosDataStart-1 .OR. ;
            (address >= BiosDataEnd .AND. address < DataBase-1) .OR. ;
            (address >= DataEnd .AND. address < RamEnd-1)
    END METHOD

    INTERNAL METHOD ReadPhysicalWord(firstAddress AS INT, secondAddress AS INT, cancellation AS CancellationToken) AS INT
        IF secondAddress == firstAddress+1
            VAR dataOffset := firstAddress-DataBase
            IF dataOffset >= 0 .AND. dataOffset < 65535
                VAR bytes := _variables:Memory:Bytes
                RETURN (INT)bytes[dataOffset] | ((INT)bytes[dataOffset+1] << 8)
            ENDIF
            IF IsPlainRamWord(firstAddress)
                RETURN (INT)_ram[firstAddress] | ((INT)_ram[secondAddress] << 8)
            ENDIF
        ENDIF
        RETURN (INT)ReadPhysicalByte(firstAddress,cancellation) | ((INT)ReadPhysicalByte(secondAddress,cancellation) << 8)
    END METHOD

    INTERNAL METHOD WritePhysicalWord(firstAddress AS INT, secondAddress AS INT, value AS INT, cancellation AS CancellationToken) AS VOID
        VAR lowByte := (BYTE)(value & 255)
        VAR highByte := (BYTE)((value >> 8) & 255)
        IF secondAddress == firstAddress+1 .AND. IsPlainRamWord(firstAddress)
            _ram[firstAddress] := lowByte
            _ram[secondAddress] := highByte
            RETURN
        ENDIF
        WritePhysicalByte(firstAddress,lowByte,cancellation)
        WritePhysicalByte(secondAddress,highByte,cancellation)
    END METHOD

    PUBLIC METHOD ReadBlock(segmentValue AS INT, offset AS INT, count AS INT, cancellation AS CancellationToken) AS BYTE[]
        VAR result := BYTE[]{count}
        FOR VAR index := 0 UPTO count-1
            result[index] := ReadByte(segmentValue,offset+index,cancellation)
        NEXT
        RETURN result
    END METHOD

    PUBLIC METHOD WriteBlock(segmentValue AS INT, offset AS INT, bytes AS BYTE[], cancellation AS CancellationToken) AS VOID
        FOR VAR index := 0 UPTO bytes:Length-1
            WriteByte(segmentValue,offset+index,bytes[index],cancellation)
        NEXT
    END METHOD
END CLASS
