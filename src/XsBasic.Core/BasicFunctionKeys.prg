USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// Per-session soft-key table. GWRAM STRTAB uses 16-byte entries terminated
// by NUL, leaving at most 15 macro bytes per standard function key.
INTERNAL SEALED CLASS BasicFunctionKeys
    PRIVATE INITONLY _definitions := List<BYTE[]>{} AS List<BYTE[]>
    PRIVATE INITONLY _codePage AS BasicCodePage

    PUBLIC CONSTRUCTOR(codePage := NULL AS BasicCodePage?)
        _codePage := codePage ?? BasicCodePage.Default
        VAR defaults := <STRING>{"LIST",e"RUN\r",e"LOAD\"",e"SAVE\"",e"CONT\r",e",\"LPT1:\"\r",e"TRON\r",e"TROFF\r","KEY ",e"SCREEN 0,0,0\r"}
        FOREACH definition AS STRING IN defaults
            _definitions:Add(_codePage:Encode(definition))
        NEXT
    END CONSTRUCTOR

    PUBLIC METHOD GetDefinition(number AS INT) AS BYTE[]
        RETURN _definitions[number-1]
    END METHOD

    PUBLIC METHOD Define(number AS INT, definition AS STRING) AS VOID
        IF number < 1 .OR. number > 10
            THROW BasicRuntimeException{5}
        ENDIF
        VAR bytes := _codePage:Encode(definition)
        VAR length := Math.Min(15,bytes:Length)
        VAR terminator := Array.IndexOf(bytes,(BYTE)0)
        IF terminator >= 0
            length := Math.Min(length,terminator)
        ENDIF
        VAR stored := BYTE[]{length}
        Array.Copy(bytes,stored,length)
        _definitions[number-1] := stored
    END METHOD

    PUBLIC STATIC METHOD ListGlyph(character AS BYTE) AS BYTE
        SWITCH (INT)character
        CASE 7
            RETURN 14
        CASE 8
            RETURN 254
        CASE 9
            RETURN 26
        CASE 10
        CASE 13
            RETURN 27
        CASE 11
            RETURN 127
        CASE 12
            RETURN 22
        CASE 28
            RETURN 16
        CASE 29
            RETURN 17
        CASE 30
            RETURN 24
        CASE 31
            RETURN 25
        END SWITCH
        RETURN character
    END METHOD

    PUBLIC STATIC METHOD LabelGlyph(character AS BYTE) AS BYTE
        // GWSTS KEYDCH substitutes octal 74 for CR and LF.
        RETURN IIF(character == 10 .OR. character == 13,(BYTE)'<',character)
    END METHOD

    PUBLIC STATIC METHOD AltKeyword(scanCode AS BYTE) AS STRING?
        SWITCH (INT)scanCode
        CASE 30
            RETURN "AUTO "
        CASE 48
            RETURN "BSAVE "
        CASE 46
            RETURN "COLOR "
        CASE 32
            RETURN "DELETE "
        CASE 18
            RETURN "ELSE "
        CASE 33
            RETURN "FOR "
        CASE 34
            RETURN "GOTO "
        CASE 35
            RETURN "HEX$ "
        CASE 23
            RETURN "INPUT "
        CASE 37
            RETURN "KEY "
        CASE 38
            RETURN "LOCATE "
        CASE 50
            RETURN "MOTOR "
        CASE 49
            RETURN "NEXT "
        CASE 24
            RETURN "OPEN "
        CASE 25
            RETURN "PRINT "
        CASE 19
            RETURN "RUN "
        CASE 31
            RETURN "SCREEN "
        CASE 20
            RETURN "THEN "
        CASE 22
            RETURN "USING "
        CASE 47
            RETURN "VAL "
        CASE 17
            RETURN "WIDTH "
        CASE 45
            RETURN "XOR "
        END SWITCH
        RETURN NULL
    END METHOD
END CLASS
