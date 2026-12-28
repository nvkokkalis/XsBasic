NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicDataItem
    INTERNAL PROPERTY LineNumber AS INT AUTO GET
    INTERNAL PROPERTY Text AS STRING AUTO GET
    INTERNAL PROPERTY StringAddress AS INT AUTO GET
    INTERNAL PROPERTY Following AS INT AUTO GET

    INTERNAL CONSTRUCTOR(lineNumber AS INT, text AS STRING, stringAddress AS INT, following AS INT)
        SELF:LineNumber := lineNumber
        SELF:Text := text
        SELF:StringAddress := stringAddress
        SELF:Following := following
    END CONSTRUCTOR
END CLASS

// DATPTR is a guest program byte position. The cursor is retained when
// RENUM changes line numbers or POKE alters bytes within the program extent.
INTERNAL SEALED CLASS BasicDataCursor
    PRIVATE INITONLY _origin AS INT
    INTERNAL PROPERTY Position AS INT AUTO GET PRIVATE SET

    INTERNAL CONSTRUCTOR(origin AS INT)
        _origin := origin
        Position := origin
    END CONSTRUCTOR

    INTERNAL METHOD Reset() AS VOID
        Position := _origin
    END METHOD

    INTERNAL METHOD Restore(memory AS BasicDataSegment, lineNumber AS INT) AS VOID
        Position := IIF(lineNumber < 0,_origin,memory:BodyAddress(lineNumber))
    END METHOD

    INTERNAL METHOD Commit(following AS INT) AS VOID
        Position := following
    END METHOD

    INTERNAL METHOD Read(program AS BasicProgram, memory AS BasicDataSegment, current AS INT, kind AS CHAR) AS BasicDataItem
        FOREACH entry AS BasicProgramLine IN program:ExecutionLines
            VAR body := memory:BodyAddress(entry:Number)
            IF body+entry:Encoded:Length < current
                LOOP
            ENDIF
            VAR tokens := entry:ExecutionTokens
            FOR VAR index := 0 UPTO tokens:Count-1
                VAR token := tokens[index]
                // DATLOP only finds DATA at statement entry, including
                // statements in a branch which was never executed.
                IF token:Kind != BasicTokenKind.Keyword .OR. token:Text != "DATA" .OR. (index > 0 .AND. tokens[index-1]:Text != ":")
                    LOOP
                ENDIF
                VAR start := body+token:EncodedOffset+1
                VAR boundary := BasicLexer.DataEnd(memory:Bytes,start,FALSE)
                IF current > boundary
                    LOOP
                ENDIF
                VAR raw := BasicFieldReader.Read(memory:Bytes,System.Math.Max(start,current),boundary,kind,OUT VAR following,OUT VAR contentAddress,memory:Options:CodePage)
                RETURN BasicDataItem{entry:Number,raw,contentAddress,following}
            NEXT
        NEXT
        THROW BasicRuntimeException{4}
    END METHOD
END CLASS
