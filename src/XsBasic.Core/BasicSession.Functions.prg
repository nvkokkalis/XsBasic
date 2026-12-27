USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD DefineFunction(parser AS BasicParser) AS VOID
        parser:Require("FN")
        IF _lineNumber < 0
            THROW BasicRuntimeException{12}
        ENDIF
        VAR name := ReadVariableName(parser)
        VAR parameters := List<STRING>{}
        IF parser:Match("(")
            REPEAT
                parameters:Add(ReadVariableName(parser))
            UNTIL !parser:Match(",")
            parser:Require(")")
        ENDIF
        parser:Require("=")
        VAR start := parser:Position
        DO WHILE !AtEnd(parser)
            parser:Take()
        ENDDO
        _runtime:DefineFunction(name,parameters:ToArray(),parser:Tokens:GetRange(start,parser:Position-start),parser:ProgramBodyAddress)
    END METHOD

    PRIVATE METHOD Randomize(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        IF !AtEnd(parser)
            VAR seed := parser:Expression(1)
            RequireEnd(parser)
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
                seed := BasicFieldReader.Parse(line,'%',-1,NULL)
            CATCH AS BasicRuntimeException
                LOOP
            END TRY
            _runtime:Random:Randomize(BasicArithmetic.NumberValue(seed,'%'))
            RETURN
        ENDDO
    END METHOD
END CLASS
