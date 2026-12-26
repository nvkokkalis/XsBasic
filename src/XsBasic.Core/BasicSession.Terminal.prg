USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteKeyCommand(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        IF parser:Match("ON")
            RequireEnd(parser)
            _terminal:SetKeyDisplay(TRUE)
        ELSEIF parser:Match("OFF")
            RequireEnd(parser)
            _terminal:SetKeyDisplay(FALSE)
        ELSEIF parser:Match("LIST")
            RequireEnd(parser)
            _terminal:ListKeys(cancellation)
        ELSE
            VAR number := ReadInteger(parser)
            parser:Require(",")
            VAR definition := parser:Expression(1):StringValue()
            RequireEnd(parser)
            _terminal:DefineKey(number,definition)
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteTextCommand(parser AS BasicParser, keyword AS STRING) AS VOID
        SWITCH keyword
        CASE "SCREEN"
            VAR args := OptionalScreenArguments(parser,<INT>{0,_terminal:Colorburst,_terminal:ActivePage,_terminal:VisiblePage},TRUE)
            _terminal:SelectTextScreen(args[0],args[1],args[2],args[3])
        CASE "PCOPY"
            VAR source := ReadInteger(parser)
            parser:Require(",")
            VAR destination := ReadInteger(parser)
            RequireEnd(parser)
            _terminal:CopyPage(source,destination)
        CASE "CLS"
            VAR mode := IIF(AtEnd(parser) .OR. parser:Peek() == ",",2,ReadInteger(parser))
            IF !parser:Match(",") .AND. !AtEnd(parser)
                THROW BasicRuntimeException{5}
            ENDIF
            RequireEnd(parser)
            _terminal:Clear(mode)
        CASE "LOCATE"
            VAR args := OptionalScreenArguments(parser,<INT>{_terminal:CursorRow,_terminal:CursorColumn,IIF(_terminal:CursorVisible,1,0),_terminal:CursorStart,_terminal:CursorEnd},FALSE)
            _terminal:Locate(args[0],args[1],args[2],args[3],args[4])
        CASE "COLOR"
            VAR args := OptionalScreenArguments(parser,<INT>{_terminal:Foreground,_terminal:Background,_terminal:Border},FALSE)
            _terminal:SetColor(args[0],args[1],args[2])
        CASE "WIDTH"
            ExecuteConsoleWidth(parser)
        CASE "VIEW"
            parser:Require("PRINT")
            LOCAL first := 1 AS INT
            LOCAL last := 24 AS INT
            IF !AtEnd(parser)
                first := ReadInteger(parser)
                parser:Require("TO")
                last := ReadInteger(parser)
            ENDIF
            RequireEnd(parser)
            _terminal:SetView(first,last)
        END SWITCH
    END METHOD

    PRIVATE METHOD ExecuteConsoleWidth(parser AS BasicParser) AS VOID
        LOCAL columns := _terminal:Width AS INT
        IF parser:Peek() != ","
            IF parser:Match("(")
                columns := ReadInteger(parser)
                parser:Require(")")
            ELSE
                VAR literal := parser:Peek()
                VAR position := parser:Position
                columns := ReadInteger(parser)
                IF parser:Position != position+1 .OR. (literal != "20" .AND. literal != "40" .AND. literal != "80")
                    THROW BasicRuntimeException{5}
                ENDIF
            ENDIF
        ENDIF
        IF parser:Match(",")
            IF !AtEnd(parser) .AND. parser:Peek() != "," .AND. ReadInteger(parser) != 25
                THROW BasicRuntimeException{5}
            ENDIF
            parser:Match(",")
        ENDIF
        RequireEnd(parser)
        _terminal:SetWidth(columns)
    END METHOD

    PRIVATE STATIC METHOD ReadInteger(parser AS BasicParser) AS INT
        RETURN BasicArithmetic.IntegerValue(parser:Expression(1))
    END METHOD

    PRIVATE STATIC METHOD OptionalScreenArguments(parser AS BasicParser, defaults AS INT[], requireArgument AS LOGIC) AS INT[]
        VAR supplied := FALSE
        FOR VAR index := 0 UPTO defaults:Length-1
            IF AtEnd(parser)
                EXIT
            ENDIF
            IF parser:Peek() != ","
                defaults[index] := ReadInteger(parser)
                supplied := TRUE
            ENDIF
            IF !parser:Match(",")
                EXIT
            ENDIF
        NEXT
        RequireEnd(parser)
        IF requireArgument .AND. !supplied
            THROW BasicRuntimeException{22}
        ENDIF
        RETURN defaults
    END METHOD
END CLASS
