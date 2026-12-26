USING System
USING System.Threading
NAMESPACE XsBasic.Core

// ADVGRP converts radian arguments to positions in an eight-octant point
// counter. Negative angles request a radius to the corresponding endpoint.
INTERNAL SEALED CLASS BasicCircleArc
    PUBLIC PROPERTY First AS INT AUTO GET
    PUBLIC PROPERTY Last AS INT AUTO GET
    PUBLIC PROPERTY JoinFirst AS LOGIC AUTO GET
    PUBLIC PROPERTY JoinLast AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(pointsPerOctant AS INT, startAngle AS BasicValue?, endAngle AS BasicValue?)
        VAR fullTurn := BasicMbf.FromDouble(2.0*Math.PI,24):AsDouble()
        VAR start := IIF(startAngle == NULL,0.0,startAngle:AsMbf(24):AsDouble())
        VAR finish := IIF(endAngle == NULL,fullTurn,endAngle:AsMbf(24):AsDouble())
        IF Math.Abs(start) > fullTurn .OR. Math.Abs(finish) > fullTurn
            THROW BasicRuntimeException{5}
        ENDIF
        JoinFirst := start < 0.0
        JoinLast := finish < 0.0
        First := (INT)Math.Round(Math.Abs(start)/fullTurn*8*pointsPerOctant,MidpointRounding.AwayFromZero)
        Last := (INT)Math.Round(Math.Abs(finish)/fullTurn*8*pointsPerOctant,MidpointRounding.AwayFromZero)
    END CONSTRUCTOR

    PUBLIC METHOD Contains(pointCount AS INT) AS LOGIC
        IF First > Last
            RETURN pointCount >= First .OR. pointCount <= Last
        ENDIF
        RETURN pointCount >= First .AND. pointCount <= Last
    END METHOD

    PUBLIC METHOD DrawRadius(pointCount AS INT) AS LOGIC
        RETURN (JoinFirst .AND. pointCount == First) .OR. (JoinLast .AND. pointCount == Last)
    END METHOD
END CLASS

INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PRIVATE PROPERTY DefaultAspect AS REAL8 => (REAL8)Mode:AspectWidth*Mode:PixelHeight/(Mode:AspectHeight*Mode:PixelWidth)

    PUBLIC METHOD Circle(center AS BasicPixelPoint, radius AS BasicValue, attribute AS INT, startAngle AS BasicValue?, endAngle AS BasicValue?, aspectValue AS BasicValue?, cancellation AS CancellationToken) AS VOID
        attribute := AttributeValue(attribute)
        VAR aspect := IIF(aspectValue == NULL,DefaultAspect,SingleCoordinate(aspectValue))
        IF aspect < 0.0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR scaleX := aspect > 1.0
        VAR fraction := (INT)Math.Round(256.0*IIF(scaleX,1.0/aspect,aspect),MidpointRounding.AwayFromZero)
        VAR pixelRadius := CircleRadius(radius,scaleX)
        VAR pointCount := (INT)Math.Round(pixelRadius*Math.Sqrt(0.5),MidpointRounding.AwayFromZero)
        VAR arc := BasicCircleArc{pointCount,startAngle,endAngle}
        _drawColor := attribute
        _current := center

        // CIRCLP walks a circle at double resolution, plotting every even Y.
        // Rounding the doubled X gives the original octant's integer pixels.
        VAR x := pixelRadius*2
        VAR y := 0
        LOCAL sum := 0 AS INT64
        DO WHILE TRUE
            IF y%2 == 0
                ReflectCircle(center,(x+1)/2,(y+1)/2,pointCount,fraction,scaleX,arc,attribute,cancellation)
                IF y >= x
                    EXIT
                ENDIF
            ENDIF
            sum += 2*y+1
            IF sum >= 0
                sum -= 2*x-1
                x--
            ENDIF
            y++
            IF y%128 == 0
                Checkpoint(cancellation)
            ENDIF
        ENDDO
        Changed()
    END METHOD

    PRIVATE METHOD CircleRadius(value AS BasicValue, scaleX AS LOGIC) AS INT
        VAR radius := value:Numeric()
        IF radius < 0.0
            THROW BasicRuntimeException{5}
        ENDIF
        IF _window != NULL
            radius := SingleCoordinate(value)
            IF scaleX
                radius *= (_viewport:Height-1)/(_window:MaximumY-_window:MinimumY)
            ELSE
                radius *= (_viewport:Width-1)/(_window:MaximumX-_window:MinimumX)
            ENDIF
        ENDIF
        RETURN BasicArithmetic.IntegerValue(radius)
    END METHOD

    PRIVATE METHOD ReflectCircle(center AS BasicPixelPoint, x AS INT, y AS INT, pointsPerOctant AS INT, fraction AS INT, scaleX AS LOGIC, arc AS BasicCircleArc, attribute AS INT, cancellation AS CancellationToken) AS VOID
        // SCALEY and CPLOT8 use an eight-bit fractional aspect with rounding.
        VAR scaledX := (x*fraction+128)/256
        VAR scaledY := (y*fraction+128)/256
        VAR xLong := IIF(scaleX,scaledX,x)
        VAR xShort := IIF(scaleX,scaledY,y)
        VAR yLong := IIF(scaleX,x,scaledX)
        VAR yShort := IIF(scaleX,y,scaledY)

        PlotArcPoint(center,xLong,-yShort,y,arc,attribute,cancellation)
        PlotArcPoint(center,-xShort,-yLong,2*pointsPerOctant+y,arc,attribute,cancellation)
        PlotArcPoint(center,-xLong,yShort,4*pointsPerOctant+y,arc,attribute,cancellation)
        PlotArcPoint(center,xShort,yLong,6*pointsPerOctant+y,arc,attribute,cancellation)
        PlotArcPoint(center,xShort,-yLong,2*pointsPerOctant-y,arc,attribute,cancellation)
        PlotArcPoint(center,-xLong,-yShort,4*pointsPerOctant-y,arc,attribute,cancellation)
        PlotArcPoint(center,-xShort,yLong,6*pointsPerOctant-y,arc,attribute,cancellation)
        PlotArcPoint(center,xLong,yShort,8*pointsPerOctant-y,arc,attribute,cancellation)
    END METHOD

    PRIVATE METHOD PlotArcPoint(center AS BasicPixelPoint, dx AS INT, dy AS INT, pointCount AS INT, arc AS BasicCircleArc, attribute AS INT, cancellation AS CancellationToken) AS VOID
        IF !arc:Contains(pointCount)
            RETURN
        ENDIF
        VAR x := center:X+dx
        VAR y := center:Y+dy
        IF arc:DrawRadius(pointCount)
            VAR first := ClampEndpoint(BasicPixelPoint{x,y})
            VAR last := ClampEndpoint(center)
            VAR phase := 0
            DrawLinePixels(first:X,first:Y,last:X,last:Y,attribute,0xffff,REF phase,cancellation)
        ELSE
            SetPixel(x,y,attribute)
        ENDIF
    END METHOD
END CLASS
