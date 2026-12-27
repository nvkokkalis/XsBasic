USING System
USING System.Collections.Generic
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
                VAR token := parser:Take()
                IF token == "IF"
                    depth++
                ELSEIF token == "ELSE"
                    IF depth == 0
                        EXIT
                    ENDIF
                    depth--
                ENDIF
            ENDDO
        ENDIF
        IF parser:PeekKind() == BasicTokenKind.NumberLiteral
            JumpLine(ReadLineNumber(parser))
        ENDIF
    END METHOD

    PRIVATE METHOD CalculatedJump(parser AS BasicParser) AS VOID
        VAR selector := BasicArithmetic.IntegerValue(parser:Expression(1))
        IF selector < 0 .OR. selector > 255
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
        VAR subroutine := parser:Match("GOSUB")
        IF !subroutine
            parser:Require("GOTO")
        ENDIF
        VAR targets := List<INT>{}
        REPEAT
            targets:Add(ReadLineNumber(parser))
        UNTIL !parser:Match(",")
        IF selector >= 1 .AND. selector <= targets:Count
            IF subroutine
                RequireStack(6)
                _returns:Push(BasicAddress{_lineNumber,parser:Position})
            ENDIF
            JumpLine(targets[selector-1])
        ENDIF
    END METHOD

    PRIVATE METHOD FindClosing(openToken AS STRING, closeToken AS STRING, start AS BasicAddress) AS BasicAddress
        LOCAL address AS BasicAddress?
        address := start
        LOCAL depth := 0 AS INT
        DO WHILE address != NULL
            VAR tokens := TokensAt(address)
            FOR VAR index := address:TokenIndex UPTO tokens:Count-1
                VAR t := tokens[index]
                IF t:Kind != BasicTokenKind.Keyword
                    LOOP
                ENDIF
                IF t:Text == openToken
                    depth++
                ELSEIF t:Text == closeToken
                    VAR count := IIF(closeToken == "NEXT",CountNextItems(tokens,index),1)
                    IF depth < count
                        RETURN BasicAddress{address:LineNumber,index,depth}
                    ENDIF
                    depth -= count
                ENDIF
            NEXT
            address := FollowingLine(address:LineNumber)
        ENDDO
        THROW BasicRuntimeException{openToken+" without "+closeToken}
    END METHOD

    PRIVATE STATIC METHOD CountNextItems(tokens AS List<BasicToken>, position AS INT) AS INT
        LOCAL count := 1 AS INT
        VAR index := position+1
        IF index < tokens:Count .AND. tokens[index]:Kind == BasicTokenKind.Identifier
            index++
            DO WHILE index+1 < tokens:Count .AND. tokens[index]:Text == "," .AND. tokens[index+1]:Kind == BasicTokenKind.Identifier
                count++
                index += 2
            ENDDO
        ENDIF
        RETURN count
    END METHOD

    PRIVATE METHOD SkipFor(closing AS BasicAddress) AS VOID
        VAR skip := closing:NextItemsToSkip+1
        IF skip < CountNextItems(TokensAt(closing),closing:TokenIndex)
            _destination := BasicAddress{closing:LineNumber,closing:TokenIndex,skip}
        ELSE
            _destination := AfterStatement(closing)
        ENDIF
    END METHOD
    PRIVATE METHOD AfterStatement(address AS BasicAddress) AS BasicAddress
        VAR tokens := TokensAt(address)
        VAR index := address:TokenIndex+1
        DO WHILE index < tokens:Count .AND. tokens[index]:Text != ":" .AND. tokens[index]:Text != "ELSE" .AND. tokens[index]:Text != "'"
            index++
        ENDDO
        RETURN BasicAddress{address:LineNumber,index}
    END METHOD

    PRIVATE METHOD BeginFor(parser AS BasicParser) AS VOID
        VAR name := _variables:Key(ReadVariableName(parser))
        _variables:EnsureReference(BasicVariableReference{name,Array.Empty<INT>()})
        VAR kind := _variables:GetValue(name):Kind
        IF kind != '%' .AND. kind != '!'
            THROW BasicRuntimeException{"Type mismatch"}
        ENDIF
        parser:Require("=")
        VAR initial := BasicArithmetic.NumberValue(parser:Expression(1),kind,_runtime:Numeric)
        parser:Require("TO")
        VAR limit := BasicArithmetic.NumberValue(parser:Expression(1),kind,_runtime:Numeric)
        VAR increment := BasicArithmetic.NumberValue(1,kind)
        IF parser:Match("STEP")
            increment := BasicArithmetic.NumberValue(parser:Expression(1),kind,_runtime:Numeric)
        ENDIF
        RequireEnd(parser)
        _variables:SetValue(name,initial)
        VAR body := BasicAddress{_lineNumber,parser:Position}
        VAR closing := FindClosing("FOR","NEXT",body)
        IF !WithinLimit(initial,limit,increment)
            SkipFor(closing)
            RETURN
        ENDIF
        FOR VAR index := _forLoops:Count-1 DOWNTO 0
            VAR candidate := _forLoops[index]
            IF String.Equals(candidate:VariableName,name,StringComparison.OrdinalIgnoreCase) .AND. candidate:Body:LineNumber == body:LineNumber .AND. candidate:Body:TokenIndex == body:TokenIndex
                _forLoops:RemoveRange(index,_forLoops:Count-index)
                EXIT
            ENDIF
        NEXT
        RequireStack(16)
        _forLoops:Add(BasicForFrame{name,limit,increment,body})
    END METHOD

    PRIVATE STATIC METHOD WithinLimit(value AS BasicValue, limit AS BasicValue, increment AS BasicValue) AS LOGIC
        IF increment:Numeric() == 0
            RETURN TRUE
        ENDIF
        RETURN IIF(increment:Numeric() > 0,value:Numeric() <= limit:Numeric(),value:Numeric() >= limit:Numeric())
    END METHOD

    PRIVATE METHOD NextFor(parser AS BasicParser, skipItems AS INT) AS VOID
        FOR VAR index := 1 UPTO skipItems
            ReadVariableName(parser)
            parser:Require(",")
        NEXT
        REPEAT
            IF _forLoops:Count == 0
                THROW BasicRuntimeException{"NEXT without FOR"}
            ENDIF
            VAR index := _forLoops:Count-1
            IF !AtEnd(parser)
                VAR name := _variables:Key(ReadVariableName(parser))
                DO WHILE index >= 0 .AND. !String.Equals(_forLoops[index]:VariableName,name,StringComparison.OrdinalIgnoreCase)
                    index--
                ENDDO
                IF index < 0
                    THROW BasicRuntimeException{"NEXT without FOR"}
                ENDIF
                _forLoops:RemoveRange(index+1,_forLoops:Count-index-1)
            ENDIF
            VAR frame := _forLoops[index]
            VAR current := _variables:GetValue(frame:VariableName)
            VAR updated := BasicArithmetic.Binary(current,"+",frame:Increment,_runtime:Numeric)
            _variables:SetValue(frame:VariableName,updated)
            IF WithinLimit(_variables:GetValue(frame:VariableName),frame:Limit,frame:Increment)
                _destination := frame:Body
                RETURN
            ENDIF
            _forLoops:RemoveAt(index)
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD BeginWhile(parser AS BasicParser, statementStart AS INT) AS VOID
        VAR closing := FindClosing("WHILE","WEND",BasicAddress{_lineNumber,parser:Position})
        VAR truth := parser:Expression(1):Numeric() != 0
        RequireEnd(parser)
        IF truth
            RequireStack(8)
            _whileLoops:Add(BasicWhileFrame{BasicAddress{_lineNumber,statementStart},closing})
        ELSE
            _destination := AfterStatement(closing)
        ENDIF
    END METHOD

    PRIVATE METHOD EndWhile(parser AS BasicParser, statementStart AS INT) AS VOID
        RequireEnd(parser)
        VAR index := _whileLoops:Count-1
        DO WHILE index >= 0
            VAR frame := _whileLoops[index]
            IF frame:Closing:LineNumber == _lineNumber .AND. frame:Closing:TokenIndex == statementStart
                _destination := frame:Condition
                _whileLoops:RemoveRange(index,_whileLoops:Count-index)
                RETURN
            ENDIF
            index--
        ENDDO
        THROW BasicRuntimeException{"WEND without WHILE"}
    END METHOD

END CLASS
