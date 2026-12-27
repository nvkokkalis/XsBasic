USING System
NAMESPACE XsBasic.Core

// BIPTRG NOTFDD/GETDEF store evenly sized elements consecutively, with
// the first subscript varying fastest. Numeric storage contains the actual
// BASIC bytes so graphics transfers can preserve every bit.
INTERNAL SEALED CLASS BasicArrayStorage
    PUBLIC PROPERTY Kind AS CHAR AUTO GET
    PUBLIC PROPERTY Limits AS INT[] AUTO GET
    PUBLIC PROPERTY LowerBound AS INT AUTO GET
    PUBLIC PROPERTY ByteLength AS INT AUTO GET
    PUBLIC PROPERTY ElementSize AS INT => BasicValueBytes.Size(Kind)
    PUBLIC PROPERTY RecordAddress AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY DataAddress AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY RecordLength AS INT => DataAddress+ByteLength-RecordAddress
    PRIVATE INITONLY _memory AS BasicDataSegment

    PUBLIC CONSTRUCTOR(memory AS BasicDataSegment, recordAddress AS INT, dataAddress AS INT, limits AS INT[], lower AS INT, kind AS CHAR)
        _memory := memory
        SELF:RecordAddress := recordAddress
        SELF:DataAddress := dataAddress
        SELF:Limits := (INT[])limits:Clone()
        SELF:LowerBound := lower
        SELF:Kind := kind
        ByteLength := CalculateSize(limits,lower,kind)
    END CONSTRUCTOR

    PUBLIC STATIC METHOD CalculateSize(limits AS INT[], lower AS INT, kind AS CHAR) AS INT
        IF limits:Length > 255
            THROW BasicRuntimeException{7}
        ENDIF
        LOCAL size := (INT64)BasicValueBytes.Size(kind) AS INT64
        FOREACH limit AS INT IN limits
            IF limit < 0
                THROW BasicRuntimeException{5}
            ENDIF
            IF limit < lower
                THROW BasicRuntimeException{9}
            ENDIF
            size *= (INT64)limit-lower+1
            IF size+1+2*limits:Length > 65535
                THROW BasicRuntimeException{7}
            ENDIF
        NEXT
        RETURN (INT)size
    END METHOD

    PUBLIC METHOD Relocate(delta AS INT) AS VOID
        RecordAddress += delta
        DataAddress += delta
    END METHOD

    PUBLIC METHOD Offset(indices AS INT[]) AS INT
        IF indices:Length != Limits:Length
            THROW BasicRuntimeException{9}
        ENDIF
        LOCAL offset := 0 AS INT
        LOCAL stride := ElementSize AS INT
        FOR VAR index := 0 UPTO indices:Length-1
            VAR subscript := indices[index]
            IF subscript < LowerBound .OR. subscript > Limits[index]
                THROW BasicRuntimeException{9}
            ENDIF
            offset += (subscript-LowerBound)*stride
            stride *= Limits[index]-LowerBound+1
        NEXT
        RETURN offset
    END METHOD

    PUBLIC METHOD GetValue(indices AS INT[]) AS BasicValue
        RETURN _memory:ReadValue(DataAddress+Offset(indices),Kind)
    END METHOD

    PUBLIC METHOD ReadBytes(offset AS INT, count AS INT) AS BYTE[]
        RequireNumericRange(offset,count)
        VAR result := BYTE[]{count}
        Array.Copy(_memory:Bytes,DataAddress+offset,result,0,count)
        RETURN result
    END METHOD

    PUBLIC METHOD WriteBytes(offset AS INT, bytes AS BYTE[]) AS VOID
        RequireNumericRange(offset,bytes:Length)
        Array.Copy(bytes,0,_memory:Bytes,DataAddress+offset,bytes:Length)
    END METHOD

    PRIVATE METHOD RequireNumericRange(offset AS INT, count AS INT) AS VOID
        IF Kind == '$'
            THROW BasicRuntimeException{13}
        ENDIF
        IF offset < 0 .OR. count < 0 .OR. offset > ByteLength-count
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD
END CLASS
