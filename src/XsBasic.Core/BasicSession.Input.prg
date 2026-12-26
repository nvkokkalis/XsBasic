USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ReadConsoleInput(parser AS BasicParser, wholeLine AS LOGIC, cancellation AS CancellationToken) AS VOID
        VAR suppressNewline := parser:Match(";")
        LOCAL prompt := "" AS STRING
        LOCAL question := !wholeLine AS LOGIC
        IF parser:PeekKind() == BasicTokenKind.StringLiteral
            prompt := parser:Take():Substring(1):TrimEnd('"')
            IF parser:Match(",")
                question := FALSE
            ELSE
                parser:Require(";")
            ENDIF
        ENDIF
        VAR start := parser:Position
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            WriteText(prompt+IIF(question,"? ",""))
            VAR line := _terminal:ReadLine(cancellation,suppressNewline)
            cancellation.ThrowIfCancellationRequested()
            IF line == NULL
                THROW BasicRuntimeException{62}
            ENDIF
            IF !suppressNewline
                NewLine()
            ENDIF
            line := line:Substring(0,Math.Min(255,line:Length))
            parser:Position := start
            IF wholeLine
                VAR reference := parser:ReadReference()
                RequireEnd(parser)
                _variables:SetValue(reference,BasicValue{line})
                RETURN
            ENDIF
            // GWMAIN INPUT validates count and types before evaluating subscripts or assigning.
            VAR kinds := InputKinds(parser)
            VAR values := List<BasicValue>{}
            LOCAL offset := 0 AS INT
            TRY
                FOREACH kind AS CHAR IN kinds
                    IF offset > line:Length
                        THROW BasicRuntimeException{2}
                    ENDIF
                    VAR raw := ReadInputField(line,REF offset,kind)
                    VAR value := ParseData(raw,kind)
                    values:Add(IIF(kind == '$',value,BasicArithmetic.NumberValue(value,kind)))
                NEXT
                IF offset <= line:Length
                    THROW BasicRuntimeException{2}
                ENDIF
            CATCH AS BasicRuntimeException
                IF _terminal:Column != 0
                    NewLine()
                ENDIF
                WriteText("?Redo from start")
                NewLine()
                LOOP
            END TRY
            parser:Position := start
            FOREACH value AS BasicValue IN values
                _variables:SetValue(parser:ReadReference(),value)
                IF !parser:Match(",")
                    EXIT
                ENDIF
            NEXT
            RETURN
        ENDDO
    END METHOD

    PRIVATE METHOD InputKinds(parser AS BasicParser) AS List<CHAR>
        VAR kinds := List<CHAR>{}
        REPEAT
            VAR key := _variables:Key(ReadVariableName(parser))
            kinds:Add(key[key:Length-1])
            IF parser:Match("(") .OR. parser:Match("[")
                LOCAL depth := 1 AS INT
                DO WHILE depth > 0
                    IF AtEnd(parser)
                        THROW BasicRuntimeException{2}
                    ENDIF
                    VAR token := parser:Take()
                    IF token == "(" .OR. token == "["
                        depth++
                    ELSEIF token == ")" .OR. token == "]"
                        depth--
                    ENDIF
                ENDDO
            ENDIF
        UNTIL !parser:Match(",")
        RequireEnd(parser)
        RETURN kinds
    END METHOD

    PRIVATE STATIC METHOD ReadInputField(line AS STRING, offset REF INT, kind AS CHAR) AS STRING
        VAR start := offset
        DO WHILE offset < line:Length .AND. Char.IsWhiteSpace(line[offset])
            offset++
        ENDDO
        IF kind == '$' .AND. offset < line:Length .AND. line[offset] == '"'
            offset++
            DO WHILE offset < line:Length .AND. line[offset] != '"'
                offset++
            ENDDO
            IF offset < line:Length
                offset++
            ENDIF
        ENDIF
        DO WHILE offset < line:Length .AND. line[offset] != ','
            offset++
        ENDDO
        VAR raw := line:Substring(start,offset-start)
        offset++
        RETURN raw
    END METHOD
END CLASS
