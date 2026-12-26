USING System
USING System.Drawing
USING System.IO
USING System.Runtime.ExceptionServices
USING System.Threading
USING Xunit
USING XsBasic.Core
USING XsBasic.Desktop
NAMESPACE XsBasic.Desktop.Tests

FUNCTION Start() AS VOID
END FUNCTION

PUBLIC CLASS PresentationTests
    [Fact];
    PUBLIC METHOD IndexedFrameFitsAspectAndPreservesPaletteOnResize() AS VOID
        RunOnSta({ =>
            USING VAR display := BasicDisplayControl{}
            VAR mode := BasicDisplayMode{1,2,2,0,0,1}
            VAR palette := <INT>{Color.Black.ToArgb(),Color.Red.ToArgb(),Color.Lime.ToArgb(),Color.Blue.ToArgb(),Color.Yellow.ToArgb(),Color.Magenta.ToArgb()}
            VAR frame := BasicIndexedSnapshot{1,mode,0,0,<BYTE>{1,2,3,4},palette,5}
            display:Size := Size{400,240}
            display:PresentFrame(frame,TRUE,TRUE)
            USING VAR wide := DrawDisplay(display)
            AssertPixel(Color.Black,wide,0,120)
            AssertPixel(Color.Magenta,wide,200,1)
            AssertPixel(Color.Red,wide,100,60)
            AssertPixel(Color.Lime,wide,300,60)
            AssertPixel(Color.Blue,wide,100,180)
            AssertPixel(Color.Yellow,wide,300,180)
            AssertPixel(Color.Magenta,wide,200,239)
            FOR VAR x := 50 UPTO 349
                VAR pixelColor := wide:GetPixel(x,60):ToArgb()
                Assert.True(pixelColor == palette[1] .OR. pixelColor == palette[2])
            NEXT
            // An unchanged frame is resized by painting the cached native raster.
            display:Size := Size{240,400}
            display:PresentFrame(frame,FALSE,FALSE)
            USING VAR tall := DrawDisplay(display)
            AssertPixel(Color.Black,tall,120,0)
            AssertPixel(Color.Magenta,tall,1,200)
            AssertPixel(Color.Red,tall,60,150)
            AssertPixel(Color.Lime,tall,180,150)
            AssertPixel(Color.Blue,tall,60,250)
            AssertPixel(Color.Yellow,tall,180,250)
            // A palette update and a different raster size both repaint correctly.
            palette[1] := Color.Cyan.ToArgb()
            display:PresentFrame(BasicIndexedSnapshot{2,mode,0,0,<BYTE>{1,2,3,4},palette,5},TRUE,TRUE)
            USING VAR recolored := DrawDisplay(display)
            AssertPixel(Color.Cyan,recolored,60,150)
            VAR resized := BasicDisplayMode{2,1,1,0,0,1}
            display:PresentFrame(BasicIndexedSnapshot{3,resized,0,0,<BYTE>{3},palette,5},TRUE,TRUE)
            USING VAR differentGeometry := DrawDisplay(display)
            AssertPixel(Color.Blue,differentGeometry,60,150)
            AssertPixel(Color.Blue,differentGeometry,180,250)
        })
    END METHOD

    [Fact];
    PUBLIC METHOD TextAndCursorBlinkRepaintTheSameSnapshot() AS VOID
        RunOnSta({ =>
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
            VAR session := BasicSession{terminal}
            Assert.True(session:SubmitLine("WIDTH 40:COLOR 31,1,2:PRINT CHR$(219);:LOCATE 1,1,1,12,13",CancellationToken.None))
            VAR frame := terminal:CaptureSnapshot()
            USING VAR display := BasicDisplayControl{}
            // A 640x480 viewport with a ten-pixel border gives predictable sample positions.
            display:Size := Size{660,500}
            display:PresentFrame(frame,TRUE,FALSE)
            USING VAR visibleText := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[15],visibleText:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[2],visibleText:GetPixel(330,3):ToArgb())
            display:PresentFrame(frame,FALSE,FALSE)
            USING VAR hiddenText := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[1],hiddenText:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[1],hiddenText:GetPixel(18,28):ToArgb())
            display:PresentFrame(frame,FALSE,TRUE)
            USING VAR cursor := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[1],cursor:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[15],cursor:GetPixel(18,28):ToArgb())
        })
    END METHOD

    PRIVATE STATIC METHOD DrawDisplay(display AS BasicDisplayControl) AS Bitmap
        VAR canvas := Bitmap{display:Width,display:Height}
        display:DrawToBitmap(canvas,Rectangle{Point.Empty,display:Size})
        RETURN canvas
    END METHOD

    PRIVATE STATIC METHOD AssertPixel(expected AS Color, canvas AS Bitmap, x AS INT, y AS INT) AS VOID
        Assert.Equal(expected:ToArgb(),canvas:GetPixel(x,y):ToArgb())
    END METHOD

    PRIVATE STATIC METHOD RunOnSta(action AS Action) AS VOID
        LOCAL failure AS ExceptionDispatchInfo?
        failure := NULL
        VAR worker := Thread{{ =>
            TRY
                action()
            CATCH ex AS Exception
                failure := ExceptionDispatchInfo.Capture(ex)
            END TRY
        }}
        worker:IsBackground := TRUE
        worker:SetApartmentState(ApartmentState.STA)
        worker:Start()
        Assert.True(worker:Join(TimeSpan.FromSeconds(10)))
        failure?:Throw()
    END METHOD
END CLASS
