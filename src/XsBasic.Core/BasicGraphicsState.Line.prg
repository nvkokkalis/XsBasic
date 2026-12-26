USING System
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicLineShape
    Segment
    Box
    FilledBox
END ENUM

INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PUBLIC METHOD Line(first AS BasicPixelPoint, last AS BasicPixelPoint, attribute AS INT, shape AS BasicLineShape, style AS INT, cancellation AS CancellationToken) AS VOID
        attribute := AttributeValue(attribute)
        _drawColor := attribute
        _current := last
        // SCALXY bounds off-screen endpoints to one pixel beyond the raster.
        // Keep the original accumulator for the next STEP/POINT operation.
        VAR start := ClampEndpoint(first)
        VAR finish := ClampEndpoint(last)
        VAR phase := 0
        SWITCH shape
        CASE BasicLineShape.FilledBox
            FillRectangle(BasicPixelBounds{Math.Min(start:X,finish:X),Math.Min(start:Y,finish:Y),Math.Max(start:X,finish:X),Math.Max(start:Y,finish:Y)},_viewport,attribute,cancellation)
        CASE BasicLineShape.Box
            VAR top := Math.Min(start:Y,finish:Y)
            VAR bottom := Math.Max(start:Y,finish:Y)
            // The documented box style order draws bottom, top, then the
            // two vertical edges, with each segment traversed from above.
            DrawLinePixels(finish:X,bottom,start:X,bottom,attribute,style,REF phase,cancellation)
            DrawLinePixels(finish:X,top,start:X,top,attribute,style,REF phase,cancellation)
            DrawLinePixels(finish:X,top,finish:X,bottom,attribute,style,REF phase,cancellation)
            DrawLinePixels(start:X,top,start:X,bottom,attribute,style,REF phase,cancellation)
        OTHERWISE
            DrawLinePixels(start:X,start:Y,finish:X,finish:Y,attribute,style,REF phase,cancellation)
        END SWITCH
        Changed()
    END METHOD

    PRIVATE METHOD ClampEndpoint(location AS BasicPixelPoint) AS BasicPixelPoint
        RETURN BasicPixelPoint{Math.Clamp(location:X,-1,Mode:PixelWidth),Math.Clamp(location:Y,-1,Mode:PixelHeight)}
    END METHOD

    PRIVATE METHOD FillRectangle(bounds AS BasicPixelBounds, clip AS BasicPixelBounds, attribute AS INT, cancellation AS CancellationToken) AS VOID
        VAR left := Math.Max(bounds:Left,clip:Left)
        VAR right := Math.Min(bounds:Right,clip:Right)
        VAR top := Math.Max(bounds:Top,clip:Top)
        VAR bottom := Math.Min(bounds:Bottom,clip:Bottom)
        IF left > right .OR. top > bottom
            RETURN
        ENDIF
        VAR width := right-left+1
        FOR VAR y := top UPTO bottom
            Array.Fill(Pixels,(BYTE)attribute,y*Mode:PixelWidth+left,width)
            IF (y-top)%32 == 31
                Checkpoint(cancellation)
            ENDIF
        NEXT
    END METHOD

    // GENGRP DOGRPH and GWSTS LINLP3: Y always increases, the larger
    // delta is the major axis, and ties advance the minor axis.
    PRIVATE METHOD DrawLinePixels(x0 AS INT, y0 AS INT, x1 AS INT, y1 AS INT, attribute AS INT, style AS INT, phase REF INT, cancellation AS CancellationToken) AS VOID
        IF y0 > y1
            VAR savedX := x0
            VAR savedY := y0
            x0 := x1
            y0 := y1
            x1 := savedX
            y1 := savedY
        ENDIF
        VAR deltaX := Math.Abs(x1-x0)
        VAR deltaY := y1-y0
        VAR directionX := IIF(x1 < x0,-1,1)
        VAR yMajor := deltaY >= deltaX
        VAR major := Math.Max(deltaX,deltaY)
        VAR minor := Math.Min(deltaX,deltaY)
        VAR sum := major/2
        VAR x := x0
        VAR y := y0
        FOR VAR index := 0 UPTO major
            IF (style & (0x8000 >> (phase & 15))) != 0
                SetPixel(x,y,attribute)
            ENDIF
            phase++
            sum += minor
            IF sum >= major .AND. major > 0
                sum -= major
                IF yMajor
                    x += directionX
                ELSE
                    y++
                ENDIF
            ENDIF
            IF yMajor
                y++
            ELSE
                x += directionX
            ENDIF
            IF index%256 == 255
                Checkpoint(cancellation)
            ENDIF
        NEXT
    END METHOD
END CLASS
