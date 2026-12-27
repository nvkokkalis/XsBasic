USING System
NAMESPACE XsBasic.Core

// GW-BASIC variable payloads are little-endian integers, MBF numbers,
// or three-byte string descriptors.
INTERNAL STATIC CLASS BasicValueBytes
    PUBLIC STATIC METHOD Size(kind AS CHAR) AS INT
        SWITCH kind
        CASE '%'
            RETURN 2
        CASE '$'
            RETURN 3
        CASE '!'
            RETURN 4
        CASE '#'
            RETURN 8
        END SWITCH
        THROW BasicRuntimeException{13}
    END METHOD

    PUBLIC STATIC METHOD ReadWord(bytes AS BYTE[], offset AS INT) AS INT
        RETURN (INT)bytes[offset]+((INT)bytes[offset+1] << 8)
    END METHOD

    PUBLIC STATIC METHOD WriteWord(bytes AS BYTE[], offset AS INT, value AS INT) AS VOID
        bytes[offset] := (BYTE)(value & 255)
        bytes[offset+1] := (BYTE)((value >> 8) & 255)
    END METHOD

    PUBLIC STATIC METHOD SignedWord(value AS INT) AS INT
        RETURN IIF(value >= 32768,value-65536,value)
    END METHOD

    PUBLIC STATIC METHOD ReadNumeric(bytes AS BYTE[], offset AS INT, kind AS CHAR) AS BasicValue
        IF kind == '%'
            RETURN BasicValue{SignedWord(ReadWord(bytes,offset)),kind}
        ENDIF
        VAR encoded := BYTE[]{Size(kind)}
        Array.Copy(bytes,offset,encoded,0,encoded:Length)
        RETURN BasicValue{BasicMbf.FromBytes(encoded)}
    END METHOD

    PUBLIC STATIC METHOD EncodeNumeric(value AS BasicValue, kind AS CHAR, context := NULL AS BasicNumericContext?) AS BYTE[]
        IF kind == '%'
            VAR encoded := BYTE[]{2}
            WriteWord(encoded,0,BasicArithmetic.IntegerValue(value))
            RETURN encoded
        ENDIF
        RETURN value:AsMbf(IIF(kind == '!',24,56),context):ToBytes()
    END METHOD

    PUBLIC STATIC METHOD WriteNumeric(bytes AS BYTE[], offset AS INT, kind AS CHAR, value AS BasicValue, context := NULL AS BasicNumericContext?) AS VOID
        VAR encoded := EncodeNumeric(value,kind,context)
        Array.Copy(encoded,0,bytes,offset,encoded:Length)
    END METHOD
END CLASS
