USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteChain(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        RefreshProgram(NULL)
        VAR merge := parser:Match("MERGE")
        VAR spec := ProgramSpec(parser:Expression(1):StringValue(),BasicFileMode.@@Input)
        VAR first := 0
        VAR transferAll := FALSE
        VAR deleteLines := FALSE
        VAR low := 0
        VAR high := 0
        IF parser:Match(",")
            IF parser:Peek() != "," .AND. !AtEnd(parser)
                first := BasicArithmetic.WordValue(parser:Expression(1))
            ENDIF
            IF parser:Match(",")
                transferAll := parser:Match("ALL")
                IF !transferAll .OR. parser:Match(",")
                    parser:Require("DELETE")
                    deleteLines := TRUE
                    ReadChainDeleteRange(parser,OUT low,OUT high)
                    IF parser:Match(",")
                        SkipCommonStatement(parser)
                    ENDIF
                ENDIF
            ENDIF
        ENDIF
        RequireEnd(parser)

        VAR scalars := HashSet<STRING>{StringComparer.OrdinalIgnoreCase}
        VAR arrays := HashSet<STRING>{StringComparer.OrdinalIgnoreCase}
        IF !transferAll
            ReadCommonDeclarations(scalars,arrays,cancellation)
        ENDIF

        LOCAL replacement AS BasicProgram
        IF merge
            _program:RequireReadable()
            VAR overlay := _program:CopyProgram()
            IF deleteLines
                overlay:DeleteRange(low,high)
            ENDIF
            replacement := BasicProgramCodec.Merge(overlay,_runtime:Files:ReadProgram(spec,cancellation,TRUE),_runtime:Numeric)
        ELSE
            replacement := LoadProgramFile(spec,cancellation)
        ENDIF
        VAR chainAddress := Int32.MaxValue
        IF _lineNumber >= 0 .AND. _currentStatement != NULL
            VAR line := _program:FindLine(_lineNumber)
            chainAddress := _variables:Memory:BodyAddress(_lineNumber)+line:ExecutionTokens[_currentStatement:TokenIndex]:EncodedOffset
        ENDIF
        VAR prepared := _variables:PrepareChain(_program,replacement,scalars,arrays,transferAll,merge,chainAddress)
        cancellation.ThrowIfCancellationRequested()
        ClearExecution(TRUE)
        _variables:AdoptChain(prepared)
        AcceptProgram(replacement)
        _destination := NULL
        IF !merge
            _traceEnabled := FALSE
        ENDIF
        CancelAuto()
        IF first != 0 .AND. replacement:FindLine(first) == NULL
            // A valid import is already installed when the start line fails.
            _currentStatement := NULL
            _restartStatement := NULL
            _stopped := TRUE
            THROW BasicRuntimeException{5}
        ENDIF
        StartProgram(IIF(first == 0,-1,first))
    END METHOD

    PRIVATE METHOD ReadChainDeleteRange(parser AS BasicParser, low OUT INT, high OUT INT) AS VOID
        IF parser:Match("-")
            low := 0
            IF AtEnd(parser) .OR. parser:Peek() == ","
                THROW BasicRuntimeException{5}
            ENDIF
            high := ReadListingLineNumber(parser)
        ELSE
            low := ReadListingLineNumber(parser)
            high := low
            IF parser:Match("-")
                IF AtEnd(parser) .OR. parser:Peek() == ","
                    THROW BasicRuntimeException{5}
                ENDIF
                high := ReadListingLineNumber(parser)
            ENDIF
        ENDIF
        IF high < low .OR. _program:FindLine(high) == NULL
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PRIVATE METHOD ReadCommonDeclarations(scalars AS HashSet<STRING>, arrays AS HashSet<STRING>, cancellation AS CancellationToken) AS VOID
        FOREACH line AS BasicProgramLine IN _program:ExecutionLines
            cancellation.ThrowIfCancellationRequested()
            VAR tokens := line:ExecutionTokens
            FOR VAR index := 0 UPTO tokens:Count-1
                VAR token := tokens[index]
                // FIVEO scans statement entries, independently of execution.
                // A COMMON directly after THEN or ELSE is not a declaration.
                IF token:Kind != BasicTokenKind.Keyword .OR. token:Text != "COMMON" .OR. (index > 0 .AND. tokens[index-1]:Text != ":")
                    LOOP
                ENDIF
                VAR declaration := BasicParser{tokens,_runtime,index+1,cancellation}
                TRY
                    ReadCommonDeclaration(declaration,scalars,arrays)
                CATCH ex AS BasicRuntimeException
                    THROW BasicRuntimeException{ex:Code,line:Number}
                END TRY
            NEXT
        NEXT
    END METHOD

    PRIVATE METHOD ReadCommonDeclaration(parser AS BasicParser, scalars AS HashSet<STRING>, arrays AS HashSet<STRING>) AS VOID
        IF AtEnd(parser)
            RETURN
        ENDIF
        REPEAT
            VAR keyText := _variables:Key(ReadVariableName(parser))
            IF parser:Match("(")
                ReadCommonRank(parser,")")
                arrays:Add(keyText)
            ELSEIF parser:Match("[")
                ReadCommonRank(parser,"]")
            ELSE
                scalars:Add(keyText)
            ENDIF
        UNTIL !parser:Match(",")
        RequireEnd(parser)
    END METHOD

    PRIVATE STATIC METHOD ReadCommonRank(parser AS BasicParser, closing AS STRING) AS VOID
        IF !parser:Match(closing)
            IF parser:PeekKind() != BasicTokenKind.NumberLiteral
                THROW BasicRuntimeException{2}
            ENDIF
            parser:Take()
            parser:Require(closing)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD SkipCommonStatement(parser AS BasicParser) AS VOID
        DO WHILE !AtEnd(parser)
            parser:Take()
        ENDDO
    END METHOD
END CLASS
