USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicVariableReference
    PUBLIC PROPERTY Name AS STRING AUTO GET
    PUBLIC PROPERTY Indices AS INT[] AUTO GET

    PUBLIC CONSTRUCTOR(name AS STRING, indices AS INT[])
        SELF:Name := name
        SELF:Indices := indices
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicArrayStorage
    PRIVATE INITONLY _limits AS INT[]
    PRIVATE INITONLY _lower AS INT
    PRIVATE INITONLY _kind AS CHAR
    PRIVATE INITONLY _elements := Dictionary<INT,BasicValue>{} AS Dictionary<INT,BasicValue>

    PUBLIC CONSTRUCTOR(limits AS INT[], lower AS INT, kind AS CHAR)
        _limits := limits
        _lower := lower
        _kind := kind
        LOCAL size := 1L AS INT64
        FOREACH limit AS INT IN limits
            IF limit < 0
                THROW InvalidOperationException{"Illegal function call"}
            ENDIF
            IF limit < lower
                THROW InvalidOperationException{"Subscript out of range"}
            ENDIF
            size *= (limit-lower+1)
            IF size > 65535
                THROW InvalidOperationException{"Out of memory"}
            ENDIF
        NEXT
        VAR elementSize := IIF(kind == '%',2,IIF(kind == '$',3,IIF(kind == '!',4,8)))
        IF size*elementSize > 65535
            THROW InvalidOperationException{"Out of memory"}
        ENDIF
    END CONSTRUCTOR

    PRIVATE METHOD Offset(indices AS INT[]) AS INT
        IF indices:Length != _limits:Length
            THROW InvalidOperationException{"Subscript out of range"}
        ENDIF
        LOCAL offset := 0 AS INT
        LOCAL stride := 1 AS INT
        FOR VAR index := 0 UPTO indices:Length-1
            VAR subscript := indices[index]
            IF subscript < _lower .OR. subscript > _limits[index]
                THROW InvalidOperationException{"Subscript out of range"}
            ENDIF
            offset += (subscript-_lower)*stride
            stride *= (_limits[index]-_lower+1)
        NEXT
        RETURN offset
    END METHOD

    PUBLIC METHOD GetValue(indices AS INT[]) AS BasicValue
        IF _elements:TryGetValue(Offset(indices),OUT VAR value)
            RETURN value
        ENDIF
        RETURN IIF(_kind == '$',BasicValue{""},BasicValue{0,_kind})
    END METHOD

    PUBLIC METHOD SetValue(indices AS INT[], value AS BasicValue) AS VOID
        _elements[Offset(indices)] := value
    END METHOD
END CLASS
