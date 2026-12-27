USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE STATIC METHOD IsTrapSwitch(keyword AS STRING) AS LOGIC
        RETURN keyword == "ON" .OR. keyword == "OFF" .OR. keyword == "STOP"
    END METHOD

    PRIVATE STATIC METHOD ReadTrapSwitch(parser AS BasicParser) AS BasicTrapMode
        VAR keyword := parser:Take()
        RequireEnd(parser)
        SWITCH keyword
        CASE "ON"
            RETURN BasicTrapMode.On
        CASE "OFF"
            RETURN BasicTrapMode.Off
        CASE "STOP"
            RETURN BasicTrapMode.Stopped
        END SWITCH
        THROW BasicRuntimeException{2}
    END METHOD

    PRIVATE STATIC METHOD ReadEventArgument(parser AS BasicParser) AS INT
        parser:Require("(")
        VAR number := ReadInteger(parser)
        parser:Require(")")
        RETURN number
    END METHOD

    PRIVATE STATIC METHOD TriggerIndex(number AS INT) AS INT
        IF number < 0 .OR. number > 6 .OR. number%2 != 0
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN BasicEventTable.FirstTrigger+number/2
    END METHOD

    PRIVATE METHOD ExecutePenSwitch(parser AS BasicParser) AS VOID
        VAR mode := ReadTrapSwitch(parser)
        IF mode != BasicTrapMode.Stopped
            _runtime:Peripherals:SetPen(mode == BasicTrapMode.On)
        ENDIF
        _runtime:Events:SetSwitch(BasicEventTable.PenSlot,mode)
    END METHOD

    PRIVATE METHOD ExecuteStrigSwitch(parser AS BasicParser) AS VOID
        IF parser:Peek() == "("
            VAR index := TriggerIndex(ReadEventArgument(parser))
            _runtime:Events:SetSwitch(index,ReadTrapSwitch(parser))
        ELSE
            IF !parser:Match("ON")
                parser:Require("OFF")
            ENDIF
            RequireEnd(parser)
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteComSwitch(parser AS BasicParser) AS VOID
        VAR number := ReadEventArgument(parser)
        VAR mode := ReadTrapSwitch(parser)
        IF number < 0 .OR. number > 2
            THROW BasicRuntimeException{5}
        ENDIF
        IF number != 0
            _runtime:Events:SetSwitch(BasicEventTable.FirstCom+number-1,mode)
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteOnEvent(parser AS BasicParser) AS LOGIC
        VAR keyword := parser:Peek()
        IF keyword != "KEY" .AND. keyword != "COM" .AND. keyword != "PEN" .AND. keyword != "STRIG" .AND. keyword != "PLAY" .AND. keyword != "TIMER"
            RETURN FALSE
        ENDIF
        // TIMER itself is also a complete numeric expression in an ordinary
        // calculated ON jump. An event registration supplies parentheses.
        IF keyword == "TIMER" .AND. (parser:Position+1 >= parser:Tokens:Count .OR. parser:Tokens[parser:Position+1]:Text != "(")
            RETURN FALSE
        ENDIF
        parser:Take()
        LOCAL index AS INT
        LOCAL timerSeconds := 0.0 AS REAL8
        LOCAL playThreshold := 0 AS INT
        SWITCH keyword
        CASE "KEY"
            index := ReadEventArgument(parser)
            IF index < 1 .OR. index > 20
                THROW BasicRuntimeException{5}
            ENDIF
        CASE "COM"
            VAR number := ReadEventArgument(parser)
            IF number < 1 .OR. number > 2
                THROW BasicRuntimeException{5}
            ENDIF
            index := BasicEventTable.FirstCom+number-1
        CASE "PEN"
            index := BasicEventTable.PenSlot
        CASE "STRIG"
            index := TriggerIndex(ReadEventArgument(parser))
        CASE "PLAY"
            index := BasicEventTable.PlaySlot
            playThreshold := ReadEventArgument(parser)
            IF playThreshold < 1 .OR. playThreshold > 32
                THROW BasicRuntimeException{5}
            ENDIF
        OTHERWISE
            index := BasicEventTable.TimerSlot
            parser:Require("(")
            timerSeconds := parser:Expression(1):Numeric()
            parser:Require(")")
            IF timerSeconds < 1 .OR. timerSeconds > 86400
                THROW BasicRuntimeException{5}
            ENDIF
        END SWITCH
        parser:Require("GOSUB")
        VAR target := ReadJumpTarget(parser)
        RequireEnd(parser)
        RefreshProgram(NULL)
        IF target != 0 .AND. _program:FindLine(target) == NULL
            THROW BasicRuntimeException{8}
        ENDIF
        IF index == BasicEventTable.TimerSlot
            _runtime:Events:SetTimer(timerSeconds)
        ELSEIF index == BasicEventTable.PlaySlot
            _runtime:Events:SetPlayThreshold(playThreshold)
        ENDIF
        _runtime:Events:SetHandler(index,target)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD DispatchEvent(cancellation AS CancellationToken) AS LOGIC
        VAR events := _runtime:Events
        events:Poll(_runtime,cancellation)
        IF _runtime:Errors:ActiveFault != NULL
            RETURN FALSE
        ENDIF
        VAR index := events:NextHandler()
        IF index < 0
            RETURN FALSE
        ENDIF
        // The interrupted statement has not run yet. Its exact position is
        // the return address, including any compound NEXT matching state.
        _runtime:ExecutionStack:Push(BasicReturnFrame{_currentStatement,index})
        events:EnterHandler(index)
        JumpLine(events:HandlerLine(index))
        // GOTRP transfers directly into the handler's first statement.
        _skipEventCheckpoint := TRUE
        RETURN TRUE
    END METHOD
END CLASS
