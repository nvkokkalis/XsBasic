USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// BIPTRG NOTFDD/GETDEF store evenly sized elements consecutively, with
// the first subscript varying fastest. Numeric storage contains the actual
// BASIC bytes so graphics transfers can preserve every bit.
INTERNAL SEALED CLASS BasicArrayStorage
    PUBLIC PROPERTY Kind AS CHAR AUTO GET
    PUBLIC PROPERTY Limits AS INT[] AUTO GET
    PUBLIC PROPERTY LowerBound AS INT AUTO GET
    PUBLIC PROPERTY ByteLength AS INT => _bytes:Length
    PUBLIC PROPERTY ElementSize AS INT => BasicValueBytes.Size(Kind)
    PRIVATE INITONLY _bytes AS BYTE[]
    PRIVATE INITONLY _strings := Dictionary<INT,BasicValue>{} AS Dictionary<INT,BasicValue>

    PUBLIC CONSTRUCTOR(limits AS INT[], lower AS INT, kind AS CHAR)
        SELF:Limits := (INT[])limits:Clone()
        SELF:LowerBound := lower
        SELF:Kind := kind
        IF limits:Length > 255
            THROW BasicRuntimeException{7}
        ENDIF
        LOCAL size := (INT64)ElementSize AS INT64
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
        _bytes := BYTE[]{(INT)size}
    END CONSTRUCTOR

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
        VAR offset := Offset(indices)
        IF Kind == '$'
            RETURN IIF(_strings:TryGetValue(offset,OUT VAR value),value,BasicValue{""})
        ENDIF
        RETURN BasicValueBytes.ReadNumeric(_bytes,offset,Kind)
    END METHOD

    PUBLIC METHOD SetValue(indices AS INT[], value AS BasicValue) AS VOID
        VAR offset := Offset(indices)
        IF Kind == '$'
            _strings[offset] := value
        ELSE
            BasicValueBytes.WriteNumeric(_bytes,offset,Kind,value)
        ENDIF
    END METHOD

    PUBLIC METHOD ReadBytes(offset AS INT, count AS INT) AS BYTE[]
        RequireNumericRange(offset,count)
        VAR result := BYTE[]{count}
        Array.Copy(_bytes,offset,result,0,count)
        RETURN result
    END METHOD

    PUBLIC METHOD WriteBytes(offset AS INT, bytes AS BYTE[]) AS VOID
        RequireNumericRange(offset,bytes:Length)
        Array.Copy(bytes,0,_bytes,offset,bytes:Length)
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
