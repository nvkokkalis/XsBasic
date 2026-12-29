USING System
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicErrors
    PRIVATE STATIC INITONLY _messages := "|NEXT without FOR|Syntax error|RETURN without GOSUB|Out of DATA|Illegal function call|Overflow|Out of memory|Undefined line number|Subscript out of range|Duplicate Definition|Division by zero|Illegal direct|Type mismatch|Out of string space|String too long|String formula too complex|Can't continue|Undefined user function|No RESUME|RESUME without error||Missing operand|Line buffer overflow|Device Timeout|Device Fault|FOR without NEXT|Out of paper||WHILE without WEND|WEND without WHILE||||||||||||||||||||FIELD overflow|Internal error|Bad file number|File not found|Bad file mode|File already open||Device I/O error|File already exists|||Disk full|Input past end|Bad record number|Bad file name||Direct statement in file|Too many files|Device Unavailable|Communication buffer overflow|Permission Denied|Disk not Ready|Disk media error|Advanced Feature|Rename across disks|Path/File access error|Path not found|Deadlock":Split('|') AS STRING[]

    PUBLIC STATIC METHOD MessageFor(code AS INT) AS STRING
        IF code > 0 .AND. code < _messages:Length .AND. !String.IsNullOrEmpty(_messages[code])
            RETURN _messages[code]
        ENDIF
        RETURN "Unprintable error"
    END METHOD

    PUBLIC STATIC METHOD CodeFor(message AS STRING) AS INT
        FOR VAR index := 1 UPTO _messages:Length-1
            IF String.Equals(message,_messages[index],StringComparison.OrdinalIgnoreCase)
                RETURN index
            ENDIF
        NEXT
        RETURN 0
    END METHOD
END CLASS

PUBLIC SEALED CLASS BasicRuntimeException INHERIT InvalidOperationException
    PUBLIC PROPERTY Code AS INT AUTO GET
    PUBLIC PROPERTY Diagnostic AS STRING? AUTO GET
    INTERNAL PROPERTY ReportedLine AS INT AUTO GET := -2
    INTERNAL PROPERTY ClearsControlStack AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(message AS STRING)
        SUPER(message)
        SELF:Code := BasicErrors.CodeFor(message)
        ClearsControlStack := Code == 7
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(code AS INT)
        SUPER(BasicErrors.MessageFor(code))
        SELF:Code := code
        ClearsControlStack := code == 7
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(code AS INT, diagnostic AS STRING)
        SELF(code)
        SELF:Diagnostic := diagnostic
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(code AS INT, reportedLine AS INT)
        SELF(code,reportedLine,code == 7)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(code AS INT, reportedLine AS INT, clearsControlStack AS LOGIC)
        SUPER(BasicErrors.MessageFor(code))
        SELF:Code := code
        SELF:ReportedLine := reportedLine
        SELF:ClearsControlStack := clearsControlStack
    END CONSTRUCTOR
END CLASS
