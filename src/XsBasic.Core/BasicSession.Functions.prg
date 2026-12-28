USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD DefineMachineFunction(parser AS BasicParser) AS VOID
        parser:ReadUsrIndex()
        parser:Require("=")
        BasicArithmetic.WordValue(parser:Expression(1))
        RequireEnd(parser)
        // The declaration is syntactically valid. Native machine-code
        // execution is outside the interpreter's modeled instruction set.
    END METHOD

    PRIVATE METHOD ExecuteMachineCall(parser AS BasicParser) AS VOID
        _runtime:RequireMemoryAccess()
        VAR location := BasicVariableReference{ReadVariableName(parser),Array.Empty<INT>()}
        _variables:EnsureReference(location)
        BasicArithmetic.IntegerValue(_variables:GetValue(location))
        IF parser:Match("(")
            REPEAT
                _variables:EnsureReference(parser:ReadReference())
            UNTIL !parser:Match(",")
            parser:Require(")")
        ENDIF
        RequireEnd(parser)
        THROW BasicRuntimeException{73}
    END METHOD

    PRIVATE METHOD DefineFunction(parser AS BasicParser) AS VOID
        parser:Require("FN")
        VAR name := ReadVariableName(parser)
        VAR slot := _variables:FunctionSlot(name)
        IF _lineNumber < 0
            THROW BasicRuntimeException{12}
        ENDIF
        // GWEVAL DEFNC3 stores the text pointer after the function name,
        // before scanning dummy variables. The body is checked by FNDOER.
        VAR line := _program:FindLine(_lineNumber)
        VAR offset := IIF(parser:Position == parser:Tokens:Count,line:Encoded:Length,parser:Tokens[parser:Position]:EncodedOffset)
        BasicValueBytes.WriteWord(_variables:Memory:Bytes,slot,parser:ProgramBodyAddress+offset)
        IF parser:Match("(")
            REPEAT
                _variables:EnsureReference(parser:ReadReference())
            UNTIL !parser:Match(",")
            parser:Require(")")
        ENDIF
        DO WHILE !AtEnd(parser)
            parser:Take()
        ENDDO
    END METHOD

    PRIVATE METHOD Randomize(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        IF !AtEnd(parser)
            VAR seed := parser:Expression(1)
            // GWMAIN STRNDS installs the explicit seed before NEWSTT.
            _runtime:Random:Randomize(seed)
            RETURN
        ENDIF
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            WriteText("Random number seed (-32768 to 32767)? ")
            VAR line := _terminal:ReadLine(cancellation)
            cancellation.ThrowIfCancellationRequested()
            NewLine()
            IF line == NULL
                THROW BasicRuntimeException{62}
            ENDIF
            LOCAL seed AS BasicValue
            TRY
                seed := BasicFieldReader.Parse(line,'%',-1,NULL,CodePage)
            // GWMAIN INPRAG repeats for unconsumed input. FRCINT runs
            // after this check and reports overflow instead of reprompting.
            CATCH ex AS BasicRuntimeException WHEN ex:Code == 2
                LOOP
            END TRY
            _runtime:Random:Randomize(BasicArithmetic.NumberValue(seed,'%'))
            RETURN
        ENDDO
    END METHOD
END CLASS
