USING System.Threading
USING System
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteKeyCommand(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        IF parser:Match("(")
            VAR number := ReadInteger(parser)
            parser:Require(")")
            _runtime:Events:SetKeySwitch(number,ReadTrapSwitch(parser))
        ELSEIF parser:Match("ON")
            _terminal:SetKeyDisplay(TRUE)
        ELSEIF parser:Match("OFF")
            _terminal:SetKeyDisplay(FALSE)
        ELSEIF parser:Match("LIST")
            _terminal:ListKeys(cancellation)
        ELSE
            VAR number := ReadInteger(parser)
            parser:Require(",")
            VAR definition := parser:Expression(1):StringValue()
            IF number >= 1 .AND. number <= 10
                // GWSTS KEYS/KEYON/KEYOF/KEYLST complete the operation
                // before returning to the final statement check.
                _terminal:DefineKey(number,definition)
            ELSE
                RequireEnd(parser)
                _runtime:Events:DefineKey(number,definition)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteTextCommand(parser AS BasicParser, keyword AS STRING, cancellation AS CancellationToken) AS VOID
        SWITCH keyword
        CASE "SCREEN"
            VAR args := OptionalScreenArguments(parser,<INT>{_terminal:Mode:ScreenMode,_terminal:Colorburst,Int32.MinValue,Int32.MinValue},TRUE,FALSE)
            _terminal:SelectScreen(args[0],args[1],args[2],args[3])
        CASE "PCOPY"
            VAR source := ReadInteger(parser)
            parser:Require(",")
            VAR destination := ReadInteger(parser)
            RequireEnd(parser)
            _terminal:CopyPage(source,destination)
        CASE "CLS"
            VAR defaultMode := IIF(_terminal:Mode:IsGraphics,1,2)
            VAR mode := IIF(AtEnd(parser) .OR. parser:Peek() == ",",defaultMode,ReadInteger(parser))
            IF !parser:Match(",") .AND. !AtEnd(parser)
                THROW BasicRuntimeException{5}
            ENDIF
            RequireEnd(parser)
            _terminal:Clear(mode)
        CASE "LOCATE"
            VAR args := OptionalScreenArguments(parser,<INT>{_terminal:CursorRow,_terminal:CursorColumn,IIF(_terminal:CursorVisible,1,0),Int32.MinValue,Int32.MinValue},FALSE,FALSE)
            IF args[4] == Int32.MinValue
                args[4] := IIF(args[3] == Int32.MinValue,_terminal:CursorEnd,args[3])
            ENDIF
            IF args[3] == Int32.MinValue
                args[3] := _terminal:CursorStart
            ENDIF
            _terminal:Locate(args[0],args[1],args[2],args[3],args[4])
        CASE "COLOR"
            VAR args := OptionalScreenArguments(parser,<INT>{Int32.MinValue,Int32.MinValue,Int32.MinValue},TRUE,TRUE)
            _terminal:SetColor(args[0],args[1],args[2])
        CASE "PALETTE"
            IF AtEnd(parser)
                _terminal:ResetPalette()
            ELSEIF parser:Match("USING")
                VAR reference := parser:ReadReference()
                RequireEnd(parser)
                VAR storage := _variables:ExistingArray(reference:Name)
                IF storage:Kind != '%'
                    THROW BasicRuntimeException{13}
                ENDIF
                VAR count := _terminal:PaletteEntryCount
                VAR bytes := storage:ReadBytes(storage:Offset(reference:Indices),count*2)
                VAR colors := INT[]{count}
                FOR VAR index := 0 UPTO count-1
                    colors[index] := BasicValueBytes.SignedWord(BasicValueBytes.ReadWord(bytes,index*2))
                NEXT
                _terminal:AssignPalette(colors)
            ELSE
                VAR attribute := ReadInteger(parser)
                parser:Require(",")
                VAR colorNumber := ReadInteger(parser)
                RequireEnd(parser)
                _terminal:AssignPalette(attribute,colorNumber)
            ENDIF
        CASE "WIDTH"
            ExecuteWidth(parser)
        CASE "VIEW"
            IF !parser:Match("PRINT")
                ExecuteGraphicsView(parser,cancellation)
                RETURN
            ENDIF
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

    PRIVATE METHOD ExecuteWidth(parser AS BasicParser) AS VOID
        IF parser:Match("LPRINT")
            VAR width := ReadInteger(parser)
            RequireEnd(parser)
            _runtime:Printers:GetPort(1):SetWidth(width)
            RETURN
        ENDIF
        IF parser:Match("#")
            VAR fileNumber := ReadInteger(parser)
            parser:Require(",")
            VAR fileWidth := ReadInteger(parser)
            RequireEnd(parser)
            IF fileNumber < 0 .OR. fileNumber > 255 .OR. fileWidth < 1 .OR. fileWidth > 255
                THROW BasicRuntimeException{5}
            ENDIF
            _runtime:Files:GetFile(fileNumber,54):SetWidth(fileWidth)
            RETURN
        ENDIF
        LOCAL columns := _terminal:Width AS INT
        IF parser:Peek() != ","
            VAR literal := parser:Peek()
            VAR position := parser:Position
            VAR parenthesized := parser:Match("(")
            VAR argument := parser:Expression(1)
            IF parenthesized
                parser:Require(")")
            ENDIF
            IF argument:Kind == '$'
                parser:Require(",")
                VAR deviceWidth := ReadInteger(parser)
                RequireEnd(parser)
                SetDeviceWidth(argument:StringValue(),deviceWidth)
                RETURN
            ENDIF
            columns := BasicArithmetic.IntegerValue(argument)
            IF !parenthesized .AND. (parser:Position != position+1 .OR. (literal != "20" .AND. literal != "40" .AND. literal != "80"))
                THROW BasicRuntimeException{5}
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

    PRIVATE METHOD SetDeviceWidth(device AS STRING, columns AS INT) AS VOID
        VAR name := device:ToUpperInvariant()
        SWITCH name
        CASE "SCRN:"
        CASE "KYBD:"
            _terminal:SetWidth(columns)
        CASE "LPT1:"
        CASE "LPT2:"
        CASE "LPT3:"
            _runtime:Printers:GetPort(name[3]-'0'):SetWidth(columns)
        CASE "COM1:"
        CASE "COM2:"
            _runtime:Peripherals:Serial:SetWidth(name[3]-'0',columns)
        CASE "CAS1:"
            THROW BasicRuntimeException{68}
        OTHERWISE
            THROW BasicRuntimeException{64}
        END SWITCH
    END METHOD

    PRIVATE STATIC METHOD ReadInteger(parser AS BasicParser) AS INT
        RETURN BasicArithmetic.IntegerValue(parser:Expression(1))
    END METHOD

    PRIVATE STATIC METHOD OptionalScreenArguments(parser AS BasicParser, defaults AS INT[], requireArgument AS LOGIC, rejectTrailing AS LOGIC) AS INT[]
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
            IF rejectTrailing .AND. AtEnd(parser)
                THROW BasicRuntimeException{22}
            ENDIF
        NEXT
        RequireEnd(parser)
        IF requireArgument .AND. !supplied
            THROW BasicRuntimeException{22}
        ENDIF
        RETURN defaults
    END METHOD
END CLASS
