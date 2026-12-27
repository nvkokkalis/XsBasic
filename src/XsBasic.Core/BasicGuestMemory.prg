NAMESPACE XsBasic.Core

// The guest address space is session-owned. Segment arithmetic wraps at the
// 8086's 20-bit physical address and block offsets wrap at sixteen bits.
INTERNAL SEALED CLASS BasicGuestMemory
    PRIVATE INITONLY _variables AS BasicVariables
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE INITONLY _ram := BYTE[]{0xA0000} AS BYTE[]
    PUBLIC PROPERTY Segment AS INT AUTO GET SET := BasicDataSegment.DefaultSegment
    PUBLIC PROPERTY ProgramDirty AS LOGIC AUTO GET PRIVATE SET
    PRIVATE CONST DataBase := BasicDataSegment.DefaultSegment*16 AS INT

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, video AS BasicVideoState)
        _variables := variables
        _video := video
    END CONSTRUCTOR

    PUBLIC METHOD AcceptProgram() AS VOID
        ProgramDirty := FALSE
    END METHOD

    PRIVATE STATIC METHOD PhysicalAddress(segmentValue AS INT, offset AS INT) AS INT
        RETURN ((segmentValue << 4)+(offset & 65535)) & 0xFFFFF
    END METHOD

    PUBLIC METHOD ReadByte(segmentValue AS INT, offset AS INT) AS BYTE
        VAR address := PhysicalAddress(segmentValue,offset)
        VAR dataOffset := address-DataBase
        IF dataOffset >= 0 .AND. dataOffset < 65536
            RETURN _variables:Memory:Bytes[dataOffset]
        ENDIF
        IF _video:TryReadGuestByte(address,OUT VAR value)
            RETURN value
        ENDIF
        RETURN IIF(address < _ram:Length,_ram[address],(BYTE)0)
    END METHOD

    PUBLIC METHOD WriteByte(segmentValue AS INT, offset AS INT, value AS BYTE) AS VOID
        VAR address := PhysicalAddress(segmentValue,offset)
        VAR dataOffset := address-DataBase
        IF dataOffset >= 0 .AND. dataOffset < 65536
            _variables:Memory:Bytes[dataOffset] := value
            IF dataOffset >= _variables:Memory:ProgramOrigin .AND. dataOffset < _variables:Memory:ProgramEnd
                ProgramDirty := TRUE
            ENDIF
            _variables:MemoryWritten(dataOffset)
        ELSEIF _video:TryWriteGuestByte(address,value)
            RETURN
        ELSEIF address < _ram:Length
            _ram[address] := value
        ENDIF
    END METHOD

    PUBLIC METHOD ReadBlock(segmentValue AS INT, offset AS INT, count AS INT) AS BYTE[]
        VAR result := BYTE[]{count}
        FOR VAR index := 0 UPTO count-1
            result[index] := ReadByte(segmentValue,offset+index)
        NEXT
        RETURN result
    END METHOD

    PUBLIC METHOD WriteBlock(segmentValue AS INT, offset AS INT, bytes AS BYTE[]) AS VOID
        FOR VAR index := 0 UPTO bytes:Length-1
            WriteByte(segmentValue,offset+index,bytes[index])
        NEXT
    END METHOD
END CLASS
