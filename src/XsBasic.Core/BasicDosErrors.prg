USING System
USING System.IO
NAMESPACE XsBasic.Core

// Keep DOS extended results independently of the interpreter's ERR/ERL.
INTERNAL SEALED CLASS BasicDosErrors
    PRIVATE _extended AS INT
    PRIVATE _errorClass AS INT
    PRIVATE _action AS INT
    PRIVATE _locus AS INT

    INTERNAL METHOD Record(code AS INT, extended AS INT, errorClass AS INT, action AS INT, locus := 2 AS INT) AS BasicRuntimeException
        _extended := extended
        _errorClass := errorClass
        _action := action
        _locus := locus
        RETURN BasicRuntimeException{code}
    END METHOD

    INTERNAL METHOD Clear() AS VOID
        _extended := 0
        _errorClass := 0
        _action := 0
        _locus := 0
    END METHOD

    INTERNAL METHOD Extended(selector AS INT) AS INT
        SWITCH selector
        CASE 0
            RETURN _extended
        CASE 1
            RETURN _errorClass
        CASE 2
            RETURN _action
        CASE 3
            RETURN _locus
        END SWITCH
        THROW BasicRuntimeException{5}
    END METHOD

    INTERNAL METHOD Translate(ex AS Exception) AS BasicRuntimeException
        IF ex IS FileNotFoundException
            RETURN Record(53,2,8,4)
        ELSEIF ex IS DirectoryNotFoundException
            RETURN Record(76,3,8,4)
        ELSEIF ex IS UnauthorizedAccessException
            RETURN Record(70,5,3,4)
        ELSEIF ex IS ArgumentException .OR. ex IS NotSupportedException
            RETURN Record(64,123,7,4)
        ENDIF
        VAR hostCode := ex:HResult & 0xFFFF
        SWITCH hostCode
        CASE 2
            RETURN Record(53,2,8,4)
        CASE 3
            RETURN Record(76,3,8,4)
        CASE 5
            RETURN Record(70,5,3,4)
        CASE 19
            RETURN Record(70,19,3,4)
        CASE 21
            RETURN Record(71,21,5,1)
        CASE 32
        CASE 33
            RETURN Record(70,hostCode,10,2)
        CASE 39
        CASE 112
            RETURN Record(61,112,1,4)
        CASE 80
        CASE 183
            RETURN Record(58,80,12,4)
        CASE 123
        CASE 206
            RETURN Record(64,123,7,4)
        END SWITCH
        RETURN Record(57,31,11,4)
    END METHOD
END CLASS
