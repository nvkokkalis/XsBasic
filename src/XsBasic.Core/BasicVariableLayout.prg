USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// BIPTRG NPUTSB stores the type size, two name characters, a count of the
// remaining characters and the remaining characters with their high bit set.
INTERNAL STATIC CLASS BasicVariableLayout
    PUBLIC STATIC METHOD NameHeader(key AS STRING, functionName := FALSE AS LOGIC) AS BYTE[]
        VAR name := key:Substring(0,key:Length-1):ToUpperInvariant()
        VAR extra := Math.Max(0,name:Length-2)
        VAR header := BYTE[]{4+extra}
        header[0] := (BYTE)BasicValueBytes.Size(key[key:Length-1])
        header[1] := (BYTE)((INT)name[0] | IIF(functionName,128,0))
        IF name:Length > 1
            header[2] := (BYTE)name[1]
        ENDIF
        header[3] := (BYTE)extra
        FOR VAR index := 0 UPTO extra-1
            header[4+index] := (BYTE)((INT)name[index+2] | 128)
        NEXT
        RETURN header
    END METHOD

    PUBLIC STATIC METHOD ArrayHeader(key AS STRING, limits AS INT[], lower AS INT, payloadSize AS INT) AS BYTE[]
        VAR name := NameHeader(key)
        VAR header := BYTE[]{name:Length+3+2*limits:Length}
        Array.Copy(name,header,name:Length)
        VAR descriptorSize := 1+2*limits:Length
        BasicValueBytes.WriteWord(header,name:Length,descriptorSize+payloadSize)
        header[name:Length+2] := (BYTE)limits:Length
        // NOTFDD pops the subscripts from the stack in reverse order.
        FOR VAR index := 0 UPTO limits:Length-1
            BasicValueBytes.WriteWord(header,name:Length+3+index*2,limits[limits:Length-1-index]-lower+1)
        NEXT
        RETURN header
    END METHOD

    PUBLIC STATIC METHOD Kind(size AS INT) AS CHAR
        SWITCH size
        CASE 2
            RETURN '%'
        CASE 3
            RETURN '$'
        CASE 4
            RETURN '!'
        CASE 8
            RETURN '#'
        END SWITCH
        THROW BasicRuntimeException{5}
    END METHOD

    PUBLIC STATIC METHOD ReadName(bytes AS BYTE[], start AS INT, boundary AS INT, following OUT INT) AS STRING
        VAR result := ReadName(bytes,start,boundary,OUT following,OUT VAR functionName)
        IF functionName
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN result
    END METHOD

    PUBLIC STATIC METHOD ReadName(bytes AS BYTE[], start AS INT, boundary AS INT, following OUT INT, functionName OUT LOGIC) AS STRING
        IF start > boundary-4
            THROW BasicRuntimeException{5}
        ENDIF
        VAR valueKind := Kind(bytes[start])
        VAR extra := (INT)bytes[start+3]
        following := start+4+extra
        IF extra > 38 .OR. following > boundary
            THROW BasicRuntimeException{5}
        ENDIF
        VAR characters := List<BYTE>{}
        functionName := (bytes[start+1] & 128) != 0
        VAR first := (BYTE)(bytes[start+1] & 127)
        IF first < 65 .OR. first > 90
            THROW BasicRuntimeException{5}
        ENDIF
        characters:Add(first)
        IF bytes[start+2] != 0
            characters:Add(bytes[start+2])
        ELSEIF extra != 0
            THROW BasicRuntimeException{5}
        ENDIF
        FOR VAR index := 0 UPTO extra-1
            VAR character := bytes[start+4+index]
            IF character < 128
                THROW BasicRuntimeException{5}
            ENDIF
            characters:Add((BYTE)(character & 127))
        NEXT
        FOREACH character AS BYTE IN characters
            IF !((character >= 65 .AND. character <= 90) .OR. (character >= 48 .AND. character <= 57) .OR. character == 46)
                THROW BasicRuntimeException{5}
            ENDIF
        NEXT
        RETURN BasicText.Decode(characters:ToArray())+valueKind:ToString()
    END METHOD
END CLASS
