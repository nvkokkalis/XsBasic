USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD Conditional(parser AS BasicParser) AS VOID
        VAR truth := parser:Expression(1):Numeric() != 0
        parser:Match(",")
        IF !parser:Match("THEN")
            parser:Require("GOTO")
        ENDIF
        IF !truth
            LOCAL depth := 0 AS INT
            DO WHILE parser:Position < parser:Tokens:Count
                VAR token := parser:Tokens[parser:Position]
                parser:Take()
                IF token:Kind != BasicTokenKind.Keyword
                    LOOP
                ENDIF
                IF token:Text == "IF"
                    depth++
                ELSEIF token:Text == "ELSE"
                    IF depth == 0
                        EXIT
                    ENDIF
                    depth--
                ENDIF
            ENDDO
        ENDIF
        IF IsLineTarget(parser)
            JumpLine(ReadJumpTarget(parser))
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD IsLineTarget(parser AS BasicParser) AS LOGIC
        RETURN parser:Position < parser:Tokens:Count .AND. parser:Tokens[parser:Position]:IsLineReference
    END METHOD

    PRIVATE STATIC METHOD ReadJumpTarget(parser AS BasicParser) AS INT
        IF !IsLineTarget(parser)
            THROW BasicRuntimeException{2}
        ENDIF
        RETURN ReadLineNumber(parser)
    END METHOD

    PRIVATE METHOD Gosub(parser AS BasicParser) AS VOID
        VAR target := ReadJumpTarget(parser)
        // RETURN skips the rest of the GOSUB statement, including the
        // unselected targets of a calculated GOSUB.
        _runtime:ExecutionStack:Push(BasicReturnFrame{AfterStatement(_currentStatement)})
        JumpLine(target)
    END METHOD

    PRIVATE METHOD CalculatedJump(parser AS BasicParser) AS VOID
        VAR selector := BasicArithmetic.IntegerValue(parser:Expression(1))
        IF selector < 0 .OR. selector > 255
            THROW BasicRuntimeException{5}
        ENDIF
        VAR subroutine := parser:Match("GOSUB")
        IF !subroutine
            parser:Require("GOTO")
        ENDIF
        LOCAL index := 1 AS INT
        REPEAT
            IF index == selector
                IF subroutine
                    Gosub(parser)
                ELSE
                    JumpLine(ReadJumpTarget(parser))
                ENDIF
                RETURN
            ENDIF
            // GWMAIN LOOPON scans a line constant if present, allowing
            // empty unselected entries. Only the selected target is resolved.
            IF IsLineTarget(parser)
                parser:Take()
            ENDIF
            index++
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD FindClosing(openToken AS STRING, closeToken AS STRING, start AS BasicAddress, cancellation AS CancellationToken) AS BasicAddress
        LOCAL address := start AS BasicAddress?
        LOCAL depth := 0 AS INT
        DO WHILE address != NULL
            cancellation.ThrowIfCancellationRequested()
            VAR tokens := TokensAt(address)
            // Scan the whole line for statement entries, including the
            // conditional GOTO spelling of THEN in the later reference.
            // Only count loops at or after the requested token address.
            LOCAL statementEntry := TRUE AS LOGIC
            LOCAL ifHeader := FALSE AS LOGIC
            FOR VAR index := 0 UPTO tokens:Count-1
                VAR token := tokens[index]
                VAR entry := statementEntry
                statementEntry := BasicParser.IsStatementBoundary(token)
                IF entry
                    ifHeader := token:Kind == BasicTokenKind.Keyword .AND. token:Text == "IF"
                ELSEIF statementEntry
                    ifHeader := FALSE
                ELSEIF ifHeader .AND. token:Kind == BasicTokenKind.Keyword .AND. (token:Text == "THEN" .OR. token:Text == "GOTO")
                    statementEntry := TRUE
                    ifHeader := FALSE
                ENDIF
                IF index < address:TokenIndex .OR. token:Kind != BasicTokenKind.Keyword .OR. !entry
                    LOOP
                ENDIF
                IF token:Text == openToken
                    depth++
                ELSEIF token:Text == closeToken
                    IF depth == 0
                        RETURN BasicAddress{address:LineNumber,index}
                    ENDIF
                    depth--
                    IF closeToken == "NEXT"
                        // NXTSCN consumes preceding variable references in a
                        // combined NEXT before matching the enclosing FOR.
                        VAR scan := BasicParser{tokens,_runtime,index+1,cancellation}
                        scan:ProgramBodyAddress := _variables:Memory:BodyAddress(address:LineNumber)
                        LOCAL item := 0 AS INT
                        TRY
                            DO WHILE !AtEnd(scan)
                                _variables:EnsureReference(scan:ReadReference())
                                IF !scan:Match(",")
                                    RequireEnd(scan)
                                    EXIT
                                ENDIF
                                item++
                                IF depth == 0
                                    RETURN BasicAddress{address:LineNumber,index,item}
                                ENDIF
                                depth--
                            ENDDO
                        CATCH ex AS BasicRuntimeException
                            THROW BasicRuntimeException{ex:Code,address:LineNumber}
                        END TRY
                    ENDIF
                ENDIF
            NEXT
            address := FollowingLine(address:LineNumber)
        ENDDO
        THROW BasicRuntimeException{openToken+" without "+closeToken}
    END METHOD

    PRIVATE STATIC METHOD SkipNextItems(parser AS BasicParser, count AS INT) AS VOID
        FOR VAR index := 1 UPTO count
            LOCAL depth := 0 AS INT
            DO WHILE TRUE
                IF AtEnd(parser)
                    THROW BasicRuntimeException{2}
                ENDIF
                IF depth == 0 .AND. parser:Match(",")
                    EXIT
                ENDIF
                VAR token := parser:Take()
                IF token == "(" .OR. token == "["
                    depth++
                ELSEIF token == ")" .OR. token == "]"
                    depth--
                ENDIF
            ENDDO
        NEXT
    END METHOD

    PRIVATE METHOD AfterStatement(address AS BasicAddress) AS BasicAddress
        VAR tokens := TokensAt(address)
        VAR index := address:TokenIndex+1
        DO WHILE index < tokens:Count .AND. !BasicParser.IsStatementBoundary(tokens[index])
            index++
        ENDDO
        RETURN BasicAddress{address:LineNumber,Math.Min(index,tokens:Count)}
    END METHOD

    PRIVATE METHOD BeginFor(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR name := _variables:Key(ReadVariableName(parser))
        _variables:EnsureReference(BasicVariableReference{name,Array.Empty<INT>()})
        VAR kind := name[name:Length-1]
        parser:Require("=")
        VAR initial := parser:Expression(1)
        IF kind == '$'
            initial:StringValue()
        ELSE
            initial := BasicArithmetic.NumberValue(initial,kind,_runtime:Numeric)
        ENDIF
        VAR body := AfterStatement(_currentStatement)
        VAR stack := _runtime:ExecutionStack
        stack:RemovePreviousFor(name,body)
        stack:Require(20)
        parser:Require("TO")
        // GWMAIN FOR saves the converted initial value before rejecting
        // string and double loop variables at GETYPR after TO.
        IF kind != '%' .AND. kind != '!'
            THROW BasicRuntimeException{13}
        ENDIF
        VAR limit := BasicArithmetic.NumberValue(parser:Expression(1),kind,_runtime:Numeric)
        VAR increment := BasicArithmetic.NumberValue(1,kind)
        IF parser:Match("STEP")
            increment := BasicArithmetic.NumberValue(parser:Expression(1),kind,_runtime:Numeric)
        ENDIF
        RequireEnd(parser)
        VAR closing := FindClosing("FOR","NEXT",body,cancellation)
        stack:Push(BasicForFrame{name,limit,increment,body,closing})
        // NEXTS validates the matching NEXT item and assigns the saved
        // initial value only after FOR has parsed and scanned its body.
        VAR scan := BasicParser{TokensAt(closing),_runtime,closing:TokenIndex+1,cancellation}
        scan:ProgramBodyAddress := _variables:Memory:BodyAddress(closing:LineNumber)
        SkipNextItems(scan,closing:NextItemsToSkip)
        TRY
            SelectFor(scan,closing)
            _variables:SetValue(name,initial)
            IF !WithinLimit(initial,limit,increment)
                stack:Truncate(stack:Depth-1)
                IF scan:Match(",")
                    _destination := BasicAddress{closing:LineNumber,closing:TokenIndex,closing:NextItemsToSkip+1}
                ELSE
                    RequireEnd(scan)
                    _destination := AfterStatement(closing)
                ENDIF
            ENDIF
        CATCH ex AS BasicRuntimeException
            THROW BasicRuntimeException{ex:Code,closing:LineNumber}
        END TRY
    END METHOD

    PRIVATE STATIC METHOD WithinLimit(value AS BasicValue, limit AS BasicValue, increment AS BasicValue) AS LOGIC
        IF increment:Numeric() == 0
            RETURN TRUE
        ENDIF
        RETURN BasicArithmetic.Binary(value,IIF(increment:Numeric() > 0,"<=",">="),limit):Numeric() != 0
    END METHOD

    PRIVATE METHOD SelectFor(parser AS BasicParser, closing AS BasicAddress) AS BasicForFrame
        LOCAL name := NULL AS STRING?
        IF !AtEnd(parser)
            VAR reference := parser:ReadReference()
            _variables:EnsureReference(reference)
            IF reference:Indices:Length != 0
                THROW BasicRuntimeException{1}
            ENDIF
            name := _variables:Key(reference:Name)
        ENDIF
        RETURN _runtime:ExecutionStack:MatchFor(name,closing)
    END METHOD

    PRIVATE METHOD NextFor(parser AS BasicParser, skipItems AS INT) AS VOID
        SkipNextItems(parser,skipItems)
        VAR stack := _runtime:ExecutionStack
        LOCAL item := skipItems AS INT
        REPEAT
            VAR closing := BasicAddress{_lineNumber,_currentStatement:TokenIndex,item}
            VAR frame := SelectFor(parser,closing)
            VAR current := _variables:GetValue(frame:VariableName)
            VAR updated := BasicArithmetic.Binary(current,"+",frame:Increment,_runtime:Numeric)
            _variables:SetValue(frame:VariableName,updated)
            IF WithinLimit(_variables:GetValue(frame:VariableName),frame:Limit,frame:Increment)
                _destination := frame:Body
                RETURN
            ENDIF
            stack:Truncate(stack:Depth-1)
            item++
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD BeginWhile(parser AS BasicParser, statementStart AS INT, cancellation AS CancellationToken) AS VOID
        VAR closing := FindClosing("WHILE","WEND",BasicAddress{_lineNumber,parser:Position},cancellation)
        VAR stack := _runtime:ExecutionStack
        stack:TakeWhile(closing)
        EvaluateWhile(parser,BasicWhileFrame{BasicAddress{_lineNumber,statementStart},closing})
    END METHOD

    PRIVATE METHOD EvaluateWhile(parser AS BasicParser, frame AS BasicWhileFrame) AS LOGIC
        VAR truth := parser:Expression(1):Numeric() != 0
        IF truth
            _runtime:ExecutionStack:Push(frame)
            RETURN TRUE
        ENDIF
        // FIVEO FLSWHL skips to the character after WEND and returns
        // through NEWSTT on the matching WEND's line.
        VAR closing := frame:Closing
        _lineNumber := closing:LineNumber
        _runtime:DirectMode := _lineNumber < 0
        _currentStatement := closing
        _restartStatement := closing
        VAR scan := BasicParser{TokensAt(closing),_runtime,closing:TokenIndex+1,parser:Cancellation}
        scan:ProgramBodyAddress := _variables:Memory:BodyAddress(_lineNumber)
        _currentParser := scan
        ValidateStatementCompletion(scan)
        _destination := BasicAddress{closing:LineNumber,scan:Position}
        RETURN FALSE
    END METHOD

    PRIVATE METHOD EndWhile(parser AS BasicParser, statementStart AS INT, cancellation AS CancellationToken) AS VOID
        RequireEnd(parser)
        VAR frame := _runtime:ExecutionStack:TakeWhile(BasicAddress{_lineNumber,statementStart})
        IF frame == NULL
            THROW BasicRuntimeException{30}
        ENDIF
        // FIVEO WEND restores the saved condition and reevaluates it,
        // including its error location, without tracing or rescanning WEND.
        VAR condition := frame:Condition
        _lineNumber := condition:LineNumber
        _runtime:DirectMode := _lineNumber < 0
        _currentStatement := condition
        _restartStatement := condition
        VAR scan := BasicParser{TokensAt(condition),_runtime,condition:TokenIndex+1,cancellation}
        scan:ProgramBodyAddress := _variables:Memory:BodyAddress(_lineNumber)
        _currentParser := scan
        IF EvaluateWhile(scan,frame)
            ValidateStatementCompletion(scan)
            _destination := BasicAddress{_lineNumber,scan:Position}
        ENDIF
    END METHOD
END CLASS
