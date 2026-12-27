USING System
USING System.Drawing
USING System.Drawing.Drawing2D
USING System.Drawing.Imaging
USING System.Runtime.InteropServices
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

// All GDI resources belong to the UI thread. The rasterizer sees only snapshots.
PUBLIC SEALED CLASS BasicDisplayControl INHERIT Control
    PRIVATE _snapshot AS BasicDisplaySnapshot?
    PRIVATE _bitmap AS Bitmap?
    PRIVATE _pixels := INT[]{0} AS INT[]
    PRIVATE _textBlinkVisible AS LOGIC
    PRIVATE _cursorBlinkVisible AS LOGIC
    PRIVATE _penDown AS LOGIC
    PRIVATE _penLocation AS Point
    PUBLIC PROPERTY PenInput AS BasicPeripheralInput? AUTO GET SET

    PUBLIC CONSTRUCTOR()
        SUPER()
        SELF:BackColor := Color.Black
        SELF:TabStop := TRUE
        SELF:SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable,TRUE)
    END CONSTRUCTOR

    PUBLIC METHOD PresentFrame(frame AS BasicDisplaySnapshot, textBlinkVisible AS LOGIC, cursorBlinkVisible AS LOGIC) AS VOID
        IF Object.ReferenceEquals(_snapshot,frame) .AND. _textBlinkVisible == textBlinkVisible .AND. _cursorBlinkVisible == cursorBlinkVisible
            RETURN
        ENDIF
        VAR mode := frame:Mode
        IF _snapshot != NULL .AND. (_snapshot:Mode:ScreenMode != mode:ScreenMode .OR. _snapshot:Mode:PixelWidth != mode:PixelWidth .OR. _snapshot:Mode:PixelHeight != mode:PixelHeight)
            ReleasePen()
        ENDIF
        IF _bitmap == NULL .OR. _bitmap:Width != mode:PixelWidth .OR. _bitmap:Height != mode:PixelHeight
            _bitmap?:Dispose()
            _bitmap := Bitmap{mode:PixelWidth,mode:PixelHeight,PixelFormat.Format32bppArgb}
            _pixels := INT[]{mode:PixelWidth*mode:PixelHeight}
        ENDIF
        BasicFrameRenderer.RenderInto(frame,_pixels,textBlinkVisible,cursorBlinkVisible)
        UploadBitmap(_bitmap)
        _snapshot := frame
        _textBlinkVisible := textBlinkVisible
        _cursorBlinkVisible := cursorBlinkVisible
        SELF:Invalidate()
    END METHOD

    // The light pen sees the visible raster and the same aspect-correct
    // viewport used for painting. Client borders are outside the screen.
    PUBLIC METHOD PostPenPosition(location AS Point, down AS LOGIC) AS LOGIC
        IF _snapshot == NULL .OR. PenInput == NULL
            RETURN FALSE
        ENDIF
        VAR client := SELF:ClientRectangle
        VAR borderSize := Math.Max(1,Math.Min(client:Width,client:Height)/50)
        VAR mode := _snapshot:Mode
        VAR viewport := FitViewport(client,mode,borderSize)
        IF viewport:IsEmpty .OR. !viewport:Contains(location)
            ReleasePen()
            RETURN FALSE
        ENDIF
        VAR x := (location:X-viewport:X)*mode:PixelWidth/viewport:Width
        VAR y := (location:Y-viewport:Y)*mode:PixelHeight/viewport:Height
        _penLocation := location
        _penDown := down
        PenInput:PostPen(x,y,Math.Min(mode:Rows,y/mode:CellHeight+1),Math.Min(mode:Columns,x/mode:CellWidth+1),down)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD ReleasePen() AS VOID
        _penDown := FALSE
        PenInput?:ReleasePen()
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseDown(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseDown(e)
        IF e:Button == MouseButtons.Right
            IF PostPenPosition(e:Location,TRUE)
                SELF:Capture := TRUE
            ENDIF
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseMove(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseMove(e)
        PostPenPosition(e:Location,_penDown)
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseUp(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseUp(e)
        IF e:Button == MouseButtons.Right
            PostPenPosition(e:Location,FALSE)
            SELF:Capture := FALSE
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseCaptureChanged(e AS EventArgs) AS VOID
        SUPER:OnMouseCaptureChanged(e)
        IF !SELF:Capture
            ReleasePen()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnLostFocus(e AS EventArgs) AS VOID
        SUPER:OnLostFocus(e)
        ReleasePen()
    END METHOD

    PROTECTED OVERRIDE METHOD OnResize(e AS EventArgs) AS VOID
        SUPER:OnResize(e)
        IF _penDown
            PostPenPosition(_penLocation,TRUE)
        ENDIF
    END METHOD

    PRIVATE METHOD UploadBitmap(bitmap AS Bitmap) AS VOID
        VAR raster := Rectangle{0,0,bitmap:Width,bitmap:Height}
        VAR data := bitmap:LockBits(raster,ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb)
        TRY
            IF data:Stride == bitmap:Width*4
                Marshal.Copy(_pixels,0,data:Scan0,_pixels:Length)
            ELSE
                FOR VAR row := 0 UPTO bitmap:Height-1
                    Marshal.Copy(_pixels,row*bitmap:Width,IntPtr.Add(data:Scan0,row*data:Stride),bitmap:Width)
                NEXT
            ENDIF
        FINALLY
            bitmap:UnlockBits(data)
        END TRY
    END METHOD

    PROTECTED OVERRIDE METHOD OnPaint(e AS PaintEventArgs) AS VOID
        SUPER:OnPaint(e)
        e:Graphics:Clear(Color.Black)
        IF _snapshot == NULL .OR. _bitmap == NULL
            RETURN
        ENDIF
        VAR client := SELF:ClientRectangle
        VAR borderSize := Math.Max(1,Math.Min(client:Width,client:Height)/50)
        VAR viewport := FitViewport(client,_snapshot:Mode,borderSize)
        IF viewport:IsEmpty
            RETURN
        ENDIF
        USING VAR brush := SolidBrush{Color.FromArgb(_snapshot:BorderColor)}
        e:Graphics:FillRectangle(brush,Rectangle.Inflate(viewport,borderSize,borderSize))
        e:Graphics:InterpolationMode := InterpolationMode.NearestNeighbor
        e:Graphics:PixelOffsetMode := PixelOffsetMode.Half
        e:Graphics:DrawImage(_bitmap,viewport,0,0,_bitmap:Width,_bitmap:Height,GraphicsUnit.Pixel)
    END METHOD

    PRIVATE STATIC METHOD FitViewport(client AS Rectangle, mode AS BasicDisplayMode, borderSize AS INT) AS Rectangle
        VAR availableWidth := client:Width-2*borderSize
        VAR availableHeight := client:Height-2*borderSize
        IF availableWidth <= 0 .OR. availableHeight <= 0
            RETURN Rectangle.Empty
        ENDIF
        VAR scale := Math.Min((REAL8)availableWidth/mode:AspectWidth,(REAL8)availableHeight/mode:AspectHeight)
        VAR viewportWidth := Math.Max(1,(INT)Math.Floor(scale*mode:AspectWidth))
        VAR viewportHeight := Math.Max(1,(INT)Math.Floor(scale*mode:AspectHeight))
        RETURN Rectangle{client:X+(client:Width-viewportWidth)/2,client:Y+(client:Height-viewportHeight)/2,viewportWidth,viewportHeight}
    END METHOD

    PROTECTED OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing
            _bitmap?:Dispose()
            _bitmap := NULL
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
