USING System
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD DefineTypes(parser AS BasicParser, keyword AS STRING) AS VOID
        VAR kind := IIF(keyword == "DEFINT",'%',IIF(keyword == "DEFSTR",'$',IIF(keyword == "DEFDBL",'#','!')))
        REPEAT
            VAR first := parser:Take()
            VAR last := first
            IF parser:Match("-")
                last := parser:Take()
            ENDIF
            IF first:Length != 1 .OR. last:Length != 1
                THROW BasicRuntimeException{2}
            ENDIF
            _variables:DefineType(first[0],last[0],kind)
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD ReadData(parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        VAR position := _dataCursor:Position
        REPEAT
            VAR reference := parser:ReadReference()
            _variables:EnsureReference(reference)
            VAR kind := _variables:GetValue(reference):Kind
            VAR item := _dataCursor:Read(_program,_variables:Memory,position,kind)
            LOCAL value AS BasicValue
            LOCAL complete AS LOGIC
            TRY
                value := BasicFieldReader.ParsePrefix(item:Text,kind,item:StringAddress,_runtime:Numeric,OUT complete,CodePage)
            CATCH ex AS BasicRuntimeException
                IF ex:Code == 2 .OR. ex:Code == 13
                    THROW BasicRuntimeException{2,item:LineNumber}
                ENDIF
                THROW
            END TRY
            _variables:SetValue(reference,value)
            IF !complete
                THROW BasicRuntimeException{2,item:LineNumber}
            ENDIF
            position := item:Following
        UNTIL !parser:Match(",")
        RequireEnd(parser)
        // GWMAIN RESFIN commits DATPTR when the entire READ has finished,
        // while variables assigned before a later failure retain their values.
        _dataCursor:Commit(position)
    END METHOD

    PRIVATE METHOD RestoreData(parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        LOCAL target := -1 AS INT
        IF !AtEnd(parser)
            target := ReadLineNumber(parser)
            IF _program:FindLine(target) == NULL
                THROW BasicRuntimeException{8}
            ENDIF
        ENDIF
        // BIMISC RESFIN updates DATPTR before returning to NEWSTT.
        _dataCursor:Restore(_variables:Memory,target)
    END METHOD
END CLASS
