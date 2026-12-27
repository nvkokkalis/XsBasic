USING System
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicPixelPoint
    PUBLIC PROPERTY X AS INT AUTO GET
    PUBLIC PROPERTY Y AS INT AUTO GET

    PUBLIC CONSTRUCTOR(x AS INT, y AS INT)
        SELF:X := x
        SELF:Y := y
    END CONSTRUCTOR
END CLASS

// Inclusive pixel bounds in absolute screen coordinates.
INTERNAL SEALED CLASS BasicPixelBounds
    PUBLIC PROPERTY Left AS INT AUTO GET
    PUBLIC PROPERTY Top AS INT AUTO GET
    PUBLIC PROPERTY Right AS INT AUTO GET
    PUBLIC PROPERTY Bottom AS INT AUTO GET
    PUBLIC PROPERTY Width AS INT => Right-Left+1
    PUBLIC PROPERTY Height AS INT => Bottom-Top+1

    PUBLIC CONSTRUCTOR(left AS INT, top AS INT, right AS INT, bottom AS INT)
        SELF:Left := left
        SELF:Top := top
        SELF:Right := right
        SELF:Bottom := bottom
    END CONSTRUCTOR

    PUBLIC METHOD Contains(x AS INT, y AS INT) AS LOGIC
        RETURN x >= Left .AND. x <= Right .AND. y >= Top .AND. y <= Bottom
    END METHOD
END CLASS

INTERNAL SEALED CLASS BasicGraphicsWindow
    PUBLIC PROPERTY MinimumX AS REAL8 AUTO GET
    PUBLIC PROPERTY MaximumX AS REAL8 AUTO GET
    PUBLIC PROPERTY MinimumY AS REAL8 AUTO GET
    PUBLIC PROPERTY MaximumY AS REAL8 AUTO GET
    PUBLIC PROPERTY ScreenCoordinates AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(x0 AS REAL8, y0 AS REAL8, x1 AS REAL8, y1 AS REAL8, screenCoordinates AS LOGIC)
        IF x0 == x1 .OR. y0 == y1
            THROW BasicRuntimeException{5}
        ENDIF
        MinimumX := Math.Min(x0,x1)
        MaximumX := Math.Max(x0,x1)
        MinimumY := Math.Min(y0,y1)
        MaximumY := Math.Max(y0,y1)
        SELF:ScreenCoordinates := screenCoordinates
    END CONSTRUCTOR
END CLASS

// The graphics cursor and coordinate transforms belong to the interpreter,
// independently of the visible page and host's raster presentation.
INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE _viewport := BasicPixelBounds{0,0,0,0} AS BasicPixelBounds
    PRIVATE _relativeView AS LOGIC
    PRIVATE _window AS BasicGraphicsWindow?
    PRIVATE _current := BasicPixelPoint{0,0} AS BasicPixelPoint
    PUBLIC PROPERTY ProgressHandler AS Action? AUTO GET SET
    PUBLIC PROPERTY Viewport AS BasicPixelBounds => _viewport
    PUBLIC PROPERTY CurrentPoint AS BasicPixelPoint => _current
    PRIVATE PROPERTY Mode AS BasicDisplayMode => _video:Mode
    PRIVATE PROPERTY OriginX AS INT => IIF(_relativeView,_viewport:Left,0)
    PRIVATE PROPERTY OriginY AS INT => IIF(_relativeView,_viewport:Top,0)

    PUBLIC CONSTRUCTOR(video AS BasicVideoState)
        _video := video
    END CONSTRUCTOR

    PUBLIC METHOD RequireGraphics() AS VOID
        IF !Mode:IsGraphics
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD ResetMode() AS VOID
        IF Mode:IsGraphics
            // POINT(fn) can still report the last graphics coordinates in
            // text mode. A newly selected graphics mode resets the window.
            _window := NULL
            _viewport := BasicPixelBounds{0,0,Mode:PixelWidth-1,Mode:PixelHeight-1}
            _relativeView := FALSE
            ResetDrawing()
        ENDIF
    END METHOD

    PUBLIC METHOD ResetDrawing() AS VOID
        _drawScale := 4
        _drawAngle := 0
        _drawColor := _video:Foreground
        CenterPosition()
    END METHOD

    PRIVATE METHOD CenterPosition() AS VOID
        IF Mode:IsGraphics
            _current := BasicPixelPoint{_viewport:Left+_viewport:Width/2,_viewport:Top+_viewport:Height/2}
        ENDIF
    END METHOD

    PUBLIC METHOD ResetView() AS VOID
        RequireGraphics()
        _viewport := BasicPixelBounds{0,0,Mode:PixelWidth-1,Mode:PixelHeight-1}
        _relativeView := FALSE
        CenterPosition()
    END METHOD

    PUBLIC METHOD SetView(first AS BasicPixelPoint, last AS BasicPixelPoint, screenCoordinates AS LOGIC, fill AS INT, border AS INT, cancellation AS CancellationToken) AS VOID
        RequireGraphics()
        VAR selected := BasicPixelBounds{Math.Min(first:X,last:X),Math.Min(first:Y,last:Y),Math.Max(first:X,last:X),Math.Max(first:Y,last:Y)}
        IF selected:Left < 0 .OR. selected:Top < 0 .OR. selected:Right >= Mode:PixelWidth .OR. selected:Bottom >= Mode:PixelHeight
            THROW BasicRuntimeException{5}
        ENDIF
        IF fill != Int32.MinValue
            fill := AttributeValue(fill)
        ENDIF
        IF border != Int32.MinValue
            border := AttributeValue(border)
        ENDIF
        VAR screenBounds := BasicPixelBounds{0,0,Mode:PixelWidth-1,Mode:PixelHeight-1}
        IF border != Int32.MinValue
            FillRectangle(BasicPixelBounds{selected:Left-1,selected:Top-1,selected:Right+1,selected:Top-1},screenBounds,border,cancellation)
            FillRectangle(BasicPixelBounds{selected:Left-1,selected:Bottom+1,selected:Right+1,selected:Bottom+1},screenBounds,border,cancellation)
            FillRectangle(BasicPixelBounds{selected:Left-1,selected:Top,selected:Left-1,selected:Bottom},screenBounds,border,cancellation)
            FillRectangle(BasicPixelBounds{selected:Right+1,selected:Top,selected:Right+1,selected:Bottom},screenBounds,border,cancellation)
        ENDIF
        IF fill != Int32.MinValue
            FillRectangle(selected,screenBounds,fill,cancellation)
        ENDIF
        _viewport := selected
        _relativeView := !screenCoordinates
        CenterPosition()
        Changed()
    END METHOD

    PUBLIC METHOD ResetWindow() AS VOID
        RequireGraphics()
        _window := NULL
    END METHOD

    PUBLIC METHOD SetWindow(x0 AS BasicValue, y0 AS BasicValue, x1 AS BasicValue, y1 AS BasicValue, screenCoordinates AS LOGIC) AS VOID
        RequireGraphics()
        _window := BasicGraphicsWindow{SingleCoordinate(x0),SingleCoordinate(y0),SingleCoordinate(x1),SingleCoordinate(y1),screenCoordinates}
    END METHOD

    PRIVATE STATIC METHOD SingleCoordinate(value AS BasicValue) AS REAL8
        RETURN value:AsMbf(24):AsDouble()
    END METHOD

    PRIVATE METHOD LogicalX(screenX AS INT) AS REAL8
        IF _window == NULL
            RETURN screenX-OriginX
        ENDIF
        IF _viewport:Width == 1
            RETURN _window:MinimumX
        ENDIF
        RETURN _window:MinimumX+(screenX-_viewport:Left)*(_window:MaximumX-_window:MinimumX)/(_viewport:Width-1)
    END METHOD

    PRIVATE METHOD LogicalY(screenY AS INT) AS REAL8
        IF _window == NULL
            RETURN screenY-OriginY
        ENDIF
        VAR first := IIF(_window:ScreenCoordinates,_window:MinimumY,_window:MaximumY)
        VAR last := IIF(_window:ScreenCoordinates,_window:MaximumY,_window:MinimumY)
        IF _viewport:Height == 1
            RETURN first
        ENDIF
        RETURN first+(screenY-_viewport:Top)*(last-first)/(_viewport:Height-1)
    END METHOD

    PRIVATE METHOD ScreenX(value AS REAL8) AS INT
        IF _window == NULL
            RETURN BasicArithmetic.IntegerValue(value+OriginX)
        ENDIF
        RETURN BasicArithmetic.IntegerValue(_viewport:Left+(value-_window:MinimumX)*(_viewport:Width-1)/(_window:MaximumX-_window:MinimumX))
    END METHOD

    PRIVATE METHOD ScreenY(value AS REAL8) AS INT
        IF _window == NULL
            RETURN BasicArithmetic.IntegerValue(value+OriginY)
        ENDIF
        VAR first := IIF(_window:ScreenCoordinates,_window:MinimumY,_window:MaximumY)
        VAR last := IIF(_window:ScreenCoordinates,_window:MaximumY,_window:MinimumY)
        RETURN BasicArithmetic.IntegerValue(_viewport:Top+(value-first)*(_viewport:Height-1)/(last-first))
    END METHOD

    PUBLIC METHOD ResolvePoint(x AS BasicValue, y AS BasicValue, relative AS LOGIC, basePoint AS BasicPixelPoint) AS BasicPixelPoint
        RequireGraphics()
        LOCAL horizontal AS REAL8
        LOCAL vertical AS REAL8
        IF _window == NULL
            horizontal := BasicArithmetic.IntegerValue(x)
            vertical := BasicArithmetic.IntegerValue(y)
        ELSE
            horizontal := SingleCoordinate(x)
            vertical := SingleCoordinate(y)
        ENDIF
        IF relative
            horizontal += LogicalX(basePoint:X)
            vertical += LogicalY(basePoint:Y)
        ENDIF
        RETURN BasicPixelPoint{ScreenX(horizontal),ScreenY(vertical)}
    END METHOD

    PUBLIC METHOD ResolveStatementPoint(x AS BasicValue, y AS BasicValue, relative AS LOGIC, basePoint AS BasicPixelPoint) AS BasicPixelPoint
        // GENGRP SCANN updates the accumulator as soon as a statement's
        // coordinate pair is read. A following expression can query it.
        _current := ResolvePoint(x,y,relative,basePoint)
        RETURN _current
    END METHOD

    PUBLIC METHOD CurrentCoordinate(selector AS INT) AS BasicValue
        SWITCH selector
        CASE 0
            RETURN BasicValue{_current:X-OriginX,'%'}
        CASE 1
            RETURN BasicValue{_current:Y-OriginY,'%'}
        CASE 2
            RETURN BasicValue{LogicalX(_current:X),'!'}
        CASE 3
            RETURN BasicValue{LogicalY(_current:Y),'!'}
        OTHERWISE
            THROW BasicRuntimeException{5}
        END SWITCH
    END METHOD

    PUBLIC METHOD MapCoordinate(value AS BasicValue, selector AS INT) AS BasicValue
        IF selector < 0 .OR. selector > 3
            THROW BasicRuntimeException{5}
        ENDIF
        value:Numeric()
        IF !Mode:IsGraphics
            RETURN BasicValue{0,'!'}
        ENDIF
        SWITCH selector
        CASE 0
            RETURN BasicValue{ScreenX(SingleCoordinate(value))-OriginX,'%'}
        CASE 1
            RETURN BasicValue{ScreenY(SingleCoordinate(value))-OriginY,'%'}
        CASE 2
            RETURN BasicValue{LogicalX(BasicArithmetic.IntegerValue(value)+OriginX),'!'}
        OTHERWISE
            RETURN BasicValue{LogicalY(BasicArithmetic.IntegerValue(value)+OriginY),'!'}
        END SWITCH
    END METHOD

    PUBLIC METHOD Point(x AS BasicValue, y AS BasicValue) AS INT
        VAR location := ResolvePoint(x,y,FALSE,_current)
        IF !_viewport:Contains(location:X,location:Y)
            RETURN -1
        ENDIF
        RETURN _video:ReadActivePixel(location:X,location:Y)
    END METHOD

    PUBLIC METHOD AttributeValue(attribute AS INT) AS INT
        RequireGraphics()
        IF attribute < 0 .OR. attribute > 255
            THROW BasicRuntimeException{5}
        ENDIF
        // The later behavioral reference saturates byte-valued pixel attributes.
        RETURN Math.Min(attribute,Mode:AttributeCount-1)
    END METHOD

    PUBLIC METHOD Plot(location AS BasicPixelPoint, attribute AS INT) AS VOID
        attribute := AttributeValue(attribute)
        _drawColor := attribute
        _current := location
        SetPixel(location:X,location:Y,attribute)
        Changed()
    END METHOD

    PRIVATE METHOD SetPixel(x AS INT, y AS INT, attribute AS INT) AS VOID
        IF _viewport:Contains(x,y)
            _video:WriteActivePixel(x,y,(BYTE)attribute)
        ENDIF
    END METHOD

    PUBLIC METHOD ClearViewport() AS VOID
        FillRectangle(_viewport,_viewport,0,CancellationToken.None)
        ResetDrawing()
    END METHOD

    PRIVATE METHOD Changed() AS VOID
        _video:MarkChanged()
        ProgressHandler?:Invoke()
    END METHOD

    PRIVATE METHOD Checkpoint(cancellation AS CancellationToken) AS VOID
        Changed()
        cancellation.ThrowIfCancellationRequested()
    END METHOD
END CLASS
