USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteGraphicsCommand(parser AS BasicParser, keyword AS STRING, cancellation AS CancellationToken) AS VOID
        VAR graphics := _terminal:Graphics
        graphics:RequireGraphics()
        SWITCH keyword
        CASE "GET"
            VAR first := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            graphics:RequireSpritePoint(first:X,first:Y)
            parser:Require("-")
            VAR last := ReadGraphicsPoint(parser,first)
            graphics:RequireSpritePoint(last:X,last:Y)
            parser:Require(",")
            VAR storage := _variables:ExistingArray(ReadVariableName(parser))
            // ADVGRP GPUTG validates each point through CHKRNG and
            // transfers the sprite before returning to NEWSTT.
            graphics:GetSprite(first,last,storage,cancellation)
        CASE "PUT"
            VAR location := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            graphics:RequireSpritePoint(location:X,location:Y)
            parser:Require(",")
            VAR storage := _variables:ExistingArray(ReadVariableName(parser))
            VAR action := BasicSpriteAction.Xor
            IF !AtEnd(parser)
                parser:Require(",")
                SWITCH parser:Take():ToUpperInvariant()
                CASE "PSET"
                    action := BasicSpriteAction.Pset
                CASE "PRESET"
                    action := BasicSpriteAction.Preset
                CASE "AND"
                    action := BasicSpriteAction.@@And
                CASE "OR"
                    action := BasicSpriteAction.@@Or
                CASE "XOR"
                    action := BasicSpriteAction.Xor
                OTHERWISE
                    THROW BasicRuntimeException{2}
                END SWITCH
            ENDIF
            graphics:PutSprite(location,storage,action,cancellation)
        CASE "PSET"
        CASE "PRESET"
            VAR location := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            VAR attribute := IIF(keyword == "PSET",_terminal:Foreground,0)
            // GENGRP ATRENT requires a comma before an attribute and
            // PSETC plots after the attribute scan, before NEWSTT.
            IF !AtEnd(parser)
                parser:Require(",")
                IF parser:Peek() != ","
                    attribute := ReadByteArgument(parser)
                ENDIF
            ENDIF
            graphics:Plot(location,attribute)
        CASE "WINDOW"
            IF AtEnd(parser)
                graphics:ResetWindow()
            ELSE
                VAR screenCoordinates := parser:Match("SCREEN")
                parser:Require("(")
                VAR x0 := parser:Expression(1)
                parser:Require(",")
                VAR y0 := parser:Expression(1)
                parser:Require(")")
                parser:Require("-")
                parser:Require("(")
                VAR x1 := parser:Expression(1)
                parser:Require(",")
                VAR y1 := parser:Expression(1)
                parser:Require(")")
                RequireEnd(parser)
                graphics:SetWindow(x0,y0,x1,y1,screenCoordinates)
            ENDIF
        CASE "CIRCLE"
            VAR center := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            parser:Require(",")
            VAR radius := parser:Expression(1)
            // ADVGRP CIRC1/CIRC2 starts drawing after the final aspect
            // expression. Earlier optional slots still require separators.
            VAR arguments := ReadDrawingArguments(parser,4,FALSE)
            VAR attribute := IIF(arguments[0] == NULL,_terminal:Foreground,BasicArithmetic.IntegerValue(arguments[0]))
            graphics:Circle(center,radius,attribute,arguments[1],arguments[2],arguments[3],cancellation)
        CASE "PAINT"
            VAR seed := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            VAR arguments := ReadDrawingArguments(parser,3)
            VAR border := IIF(arguments[1] == NULL,Int32.MinValue,BasicArithmetic.IntegerValue(arguments[1]))
            graphics:Paint(seed,arguments[0],border,arguments[2],cancellation,CodePage)
        CASE "DRAW"
            VAR source := parser:Expression(1):StringValue()
            graphics:Draw(source,_runtime,cancellation)
        END SWITCH
    END METHOD

    PRIVATE STATIC METHOD ReadDrawingArguments(parser AS BasicParser, count AS INT, checkFinalTerminator := TRUE AS LOGIC) AS BasicValue[]
        VAR arguments := BasicValue[]{count}
        FOR VAR index := 0 UPTO count-1
            IF !parser:Match(",")
                EXIT
            ENDIF
            IF AtEnd(parser)
                THROW BasicRuntimeException{22}
            ENDIF
            IF parser:Peek() != ","
                arguments[index] := parser:Expression(1)
            ENDIF
        NEXT
        IF checkFinalTerminator .OR. arguments[count-1] == NULL
            RequireEnd(parser)
        ENDIF
        RETURN arguments
    END METHOD

    PRIVATE METHOD ReadGraphicsPoint(parser AS BasicParser, basePoint AS BasicPixelPoint) AS BasicPixelPoint
        VAR relative := parser:Match("STEP")
        parser:Require("(")
        VAR horizontal := parser:Expression(1)
        parser:Require(",")
        VAR vertical := parser:Expression(1)
        parser:Require(")")
        RETURN _terminal:Graphics:ResolveStatementPoint(horizontal,vertical,relative,basePoint)
    END METHOD

    PRIVATE STATIC METHOD ReadPhysicalPoint(parser AS BasicParser) AS BasicPixelPoint
        parser:Require("(")
        VAR horizontal := ReadInteger(parser)
        parser:Require(",")
        VAR vertical := ReadInteger(parser)
        parser:Require(")")
        RETURN BasicPixelPoint{horizontal,vertical}
    END METHOD

    PRIVATE METHOD ExecuteGraphicsView(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR graphics := _terminal:Graphics
        graphics:RequireGraphics()
        IF AtEnd(parser)
            graphics:ResetView()
            RETURN
        ENDIF
        VAR screenCoordinates := parser:Match("SCREEN")
        VAR first := ReadPhysicalPoint(parser)
        parser:Require("-")
        VAR last := ReadPhysicalPoint(parser)
        VAR fill := Int32.MinValue
        VAR border := Int32.MinValue
        IF parser:Match(",")
            IF parser:Peek() != ","
                fill := ReadInteger(parser)
            ENDIF
            IF parser:Match(",")
                border := ReadInteger(parser)
            ENDIF
        ENDIF
        RequireEnd(parser)
        graphics:SetView(first,last,screenCoordinates,fill,border,cancellation)
    END METHOD

    PRIVATE METHOD ExecuteGraphicsLine(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR graphics := _terminal:Graphics
        graphics:RequireGraphics()
        VAR first := graphics:CurrentPoint
        IF parser:Peek() != "-"
            first := ReadGraphicsPoint(parser,first)
        ENDIF
        parser:Require("-")
        VAR last := ReadGraphicsPoint(parser,first)
        VAR attribute := _terminal:Foreground
        VAR shape := BasicLineShape.Segment
        VAR style := 0xffff
        IF parser:Match(",")
            IF parser:Peek() != ","
                attribute := ReadInteger(parser)
            ENDIF
            IF parser:Match(",")
                IF parser:Match("BF")
                    shape := BasicLineShape.FilledBox
                ELSEIF parser:Match("B")
                    shape := IIF(parser:Match("F"),BasicLineShape.FilledBox,BasicLineShape.Box)
                ELSEIF parser:Peek() != ","
                    THROW BasicRuntimeException{2}
                ENDIF
                IF parser:Match(",")
                    style := ReadInteger(parser) & 0xffff
                ENDIF
            ENDIF
        ENDIF
        RequireEnd(parser)
        graphics:Line(first,last,attribute,shape,style,cancellation)
    END METHOD
END CLASS
