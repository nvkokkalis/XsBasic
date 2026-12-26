USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteGraphicsCommand(parser AS BasicParser, keyword AS STRING, cancellation AS CancellationToken) AS VOID
        VAR graphics := _terminal:Graphics
        graphics:RequireGraphics()
        SWITCH keyword
        CASE "PSET"
        CASE "PRESET"
            VAR location := ReadGraphicsPoint(parser,graphics:CurrentPoint)
            VAR attribute := IIF(keyword == "PSET",_terminal:Foreground,0)
            IF parser:Match(",")
                attribute := ReadInteger(parser)
            ENDIF
            RequireEnd(parser)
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
        END SWITCH
    END METHOD

    PRIVATE METHOD ReadGraphicsPoint(parser AS BasicParser, basePoint AS BasicPixelPoint) AS BasicPixelPoint
        VAR relative := parser:Match("STEP")
        parser:Require("(")
        VAR horizontal := parser:Expression(1)
        parser:Require(",")
        VAR vertical := parser:Expression(1)
        parser:Require(")")
        RETURN _terminal:Graphics:ResolvePoint(horizontal,vertical,relative,basePoint)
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
