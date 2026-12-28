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
        IF wholeLine
            // GWMAIN LINE/QTINP resolves the destination after displaying
            // the prompt and before SINLIN reads any keyboard input.
            cancellation.ThrowIfCancellationRequested()
            WriteText(prompt)
            VAR reference := parser:ReadReference()
            PrepareInputTarget(reference,TRUE)
            VAR line := ReadInputLine(cancellation,suppressNewline)
            _variables:SetValue(reference,BasicValue{line})
            RETURN
        ENDIF
        VAR start := parser:Position
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            WriteText(prompt+IIF(question,"? ",""))
            VAR line := ReadInputLine(cancellation,suppressNewline)
            parser:Position := start
            // GWMAIN INPUT validates count and types before evaluating subscripts or assigning.
            VAR kinds := InputKinds(parser)
            VAR values := List<BasicValue>{}
            LOCAL offset := 0 AS INT
            TRY
                VAR bytes := CodePage:Encode(line)
                FOREACH kind AS CHAR IN kinds
                    IF offset > bytes:Length
                        THROW BasicRuntimeException{2}
                    ENDIF
                    VAR raw := BasicFieldReader.Read(bytes,offset,bytes:Length,kind,OUT VAR nextOffset,OUT NULL,CodePage)
                    offset := nextOffset
                    VAR value := BasicFieldReader.Parse(raw,kind,-1,NULL,CodePage)
                    values:Add(IIF(kind == '$',value,BasicArithmetic.NumberValue(value,kind)))
                NEXT
                IF offset <= bytes:Length
                    THROW BasicRuntimeException{2}
                ENDIF
            CATCH AS BasicRuntimeException
                IF _terminal:StandardOutput:Column != 0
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

    PRIVATE METHOD ReadInputLine(cancellation AS CancellationToken, suppressNewline AS LOGIC) AS STRING
        VAR line := _terminal:ReadLine(cancellation,suppressNewline)
        cancellation.ThrowIfCancellationRequested()
        IF line == NULL
            THROW BasicRuntimeException{62}
        ENDIF
        IF !suppressNewline
            NewLine()
        ENDIF
        RETURN line:Substring(0,Math.Min(255,line:Length))
    END METHOD

    PRIVATE METHOD PrepareInputTarget(reference AS BasicVariableReference, wholeLine AS LOGIC) AS CHAR
        // GWMAIN LOPDAT and DSKCOM DLINE call PTRGET before the read.
        // Allocation and subscript errors precede type checks and I/O.
        _variables:EnsureReference(reference)
        VAR key := _variables:Key(reference:Name)
        VAR kind := key[key:Length-1]
        IF wholeLine .AND. kind != '$'
            THROW BasicRuntimeException{13}
        ENDIF
        RETURN kind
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

END CLASS
