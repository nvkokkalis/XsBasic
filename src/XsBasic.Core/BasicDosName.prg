USING System
NAMESPACE XsBasic.Core

// DOS names are single-byte fields. Keep filename case conversion
// independent of Windows Unicode casing and preserve unpaired OEM bytes.
INTERNAL STATIC CLASS BasicDosName
    INTERNAL STATIC METHOD Normalize(name AS STRING, codePage := NULL AS BasicCodePage?) AS STRING?
        VAR page := codePage ?? BasicCodePage.Default
        VAR pieces := name:Trim(' '):Split('.')
        VAR stem := NormalizePart(pieces[0]:Substring(0,Math.Min(8,pieces[0]:Length)),FALSE,page)
        VAR extension := IIF(pieces:Length < 2,"",NormalizePart(pieces[1]:Substring(0,Math.Min(3,pieces[1]:Length)),FALSE,page))
        IF String.IsNullOrEmpty(stem) .OR. extension == NULL
            RETURN NULL
        ENDIF
        RETURN stem+IIF(extension:Length > 0,"."+extension,"")
    END METHOD

    // An existing name is a usable DOS alias only if it already fits 8.3.
    // Truncation belongs to guest lookup/creation, not host alias discovery.
    INTERNAL STATIC METHOD Existing(name AS STRING, codePage := NULL AS BasicCodePage?) AS STRING?
        VAR normalized := Normalize(name,codePage)
        RETURN IIF(normalized != NULL .AND. normalized == Uppercase(name,codePage),normalized,NULL)
    END METHOD

    INTERNAL STATIC METHOD Uppercase(value AS STRING, codePage := NULL AS BasicCodePage?) AS STRING?
        VAR page := codePage ?? BasicCodePage.Default
        RETURN IIF(TryUppercaseBytes(value,OUT VAR bytes,page),page:Decode(bytes),NULL)
    END METHOD

    PRIVATE STATIC METHOD NormalizePart(value AS STRING, wildcard AS LOGIC, page AS BasicCodePage) AS STRING?
        IF !TryUppercaseBytes(value,OUT VAR bytes,page)
            RETURN NULL
        ENDIF
        FOREACH character AS BYTE IN bytes
            IF character < 32 .OR. character == 127 .OR. e"\"+.,/:;<=>\\[]|":Contains((CHAR)character)
                RETURN NULL
            ENDIF
            IF !wildcard .AND. (character == (BYTE)'*' .OR. character == (BYTE)'?')
                RETURN NULL
            ENDIF
        NEXT
        RETURN page:Decode(bytes)
    END METHOD

    PRIVATE STATIC METHOD TryUppercaseBytes(value AS STRING, bytes OUT BYTE[], page AS BasicCodePage) AS LOGIC
        IF !page:TryEncode(value,OUT bytes)
            RETURN FALSE
        ENDIF
        FOR VAR index := 0 UPTO bytes:Length-1
            bytes[index] := UppercaseByte(bytes[index],page)
        NEXT
        RETURN TRUE
    END METHOD

    PRIVATE STATIC METHOD UppercaseByte(value AS BYTE, page AS BasicCodePage) AS BYTE
        IF value >= (BYTE)'a' .AND. value <= (BYTE)'z'
            RETURN (BYTE)(value-32)
        ENDIF
        IF page:Number != 437
            VAR character := page:DecodeCharacter(value)
            VAR upper := Char.ToUpperInvariant(character)
            RETURN IIF(upper != character .AND. page:TryEncodeCharacter(upper,OUT VAR code),code,value)
        ENDIF
        // Model the available uppercase Latin pairs in CP437. Authentic DOS
        // country-specific filename case tables may also remove accents.
        SWITCH (INT)value
        CASE 0x81
            RETURN 0x9a
        CASE 0x82
            RETURN 0x90
        CASE 0x84
            RETURN 0x8e
        CASE 0x86
            RETURN 0x8f
        CASE 0x87
            RETURN 0x80
        CASE 0x91
            RETURN 0x92
        CASE 0x94
            RETURN 0x99
        CASE 0xa4
            RETURN 0xa5
        END SWITCH
        RETURN value
    END METHOD

    // DOS 3.3 function 29h expands '*' to question marks through the end
    // of its field. Both filename fields are padded with spaces to 8 and 3.
    INTERNAL STATIC METHOD Pattern(value AS STRING, codePage := NULL AS BasicCodePage?) AS STRING
        VAR page := codePage ?? BasicCodePage.Default
        IF value == "." .OR. value == ".."
            RETURN value:PadRight(11)
        ENDIF
        VAR pieces := value:Split('.')
        IF pieces:Length > 2
            THROW BasicRuntimeException{64}
        ENDIF
        VAR stem := NormalizePart(pieces[0],TRUE,page)
        VAR extension := IIF(pieces:Length == 2,NormalizePart(pieces[1],TRUE,page),"")
        IF stem == NULL .OR. extension == NULL
            THROW BasicRuntimeException{64}
        ENDIF
        RETURN PatternPart(stem,8)+PatternPart(extension,3)
    END METHOD

    PRIVATE STATIC METHOD PatternPart(value AS STRING, size AS INT) AS STRING
        VAR star := value:IndexOf('*')
        IF star >= 0 .AND. star < size
            RETURN value:Substring(0,star):PadRight(size,'?')
        ENDIF
        RETURN value:Substring(0,Math.Min(size,value:Length)):PadRight(size)
    END METHOD

    INTERNAL STATIC METHOD Padded(name AS STRING) AS STRING
        IF name == "." .OR. name == ".."
            RETURN name:PadRight(11)
        ENDIF
        VAR pieces := name:Split('.')
        RETURN pieces[0]:PadRight(8)+IIF(pieces:Length == 2,pieces[1],""):PadRight(3)
    END METHOD

    INTERNAL STATIC METHOD Matches(pattern AS STRING, name AS STRING) AS LOGIC
        VAR candidate := Padded(name)
        FOR VAR index := 0 UPTO 10
            IF pattern[index] != '?' .AND. pattern[index] != candidate[index]
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD
END CLASS
