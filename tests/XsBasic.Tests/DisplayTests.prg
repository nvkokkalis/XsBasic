USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS DisplayTests
    [Fact];
    PUBLIC METHOD TextRasterUsesCp437MasksAndAttributes() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"COLOR 14,1,4:PRINT \"A\";CHR$(179);CHR$(219);",CancellationToken.None))
        VAR frame := terminal:CaptureSnapshot()
        VAR pixels := INT[]{frame:Mode:PixelWidth*frame:Mode:PixelHeight}
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,FALSE)
        Assert.Equal(640,frame:Mode:PixelWidth)
        Assert.Equal(350,frame:Mode:PixelHeight)
        Assert.Equal(25,frame:Rows)
        Assert.Equal(BasicVideoPalette.Ega[4],frame:BorderColor)
        VAR lightYellow := BasicVideoPalette.Ega[14]
        VAR blue := BasicVideoPalette.Ega[1]
        // PC Face EGA8x14: A row 2 is 0x10; vertical line 0x18; full block 0xFF.
        Assert.Equal(blue,pixels[2*640+2])
        Assert.Equal(lightYellow,pixels[2*640+3])
        Assert.Equal(blue,pixels[2*640+4])
        Assert.Equal(blue,pixels[8+2])
        Assert.Equal(lightYellow,pixels[8+3])
        Assert.Equal(lightYellow,pixels[8+4])
        Assert.Equal(blue,pixels[8+5])
        Assert.Equal(lightYellow,pixels[16])
        Assert.Equal(lightYellow,pixels[13*640+23])
    END METHOD

    [Fact];
    PUBLIC METHOD BlinkingTextAndCursorUseIndependentPhases() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("WIDTH 40:COLOR 31,1:PRINT CHR$(219);:LOCATE 1,1,1,12,13",CancellationToken.None))
        VAR frame := terminal:CaptureSnapshot()
        VAR pixels := INT[]{frame:Mode:PixelWidth*frame:Mode:PixelHeight}
        VAR foreground := BasicVideoPalette.Ega[15]
        VAR background := BasicVideoPalette.Ega[1]
        Assert.Equal(320,frame:Mode:PixelWidth)
        BasicFrameRenderer.RenderInto(frame,pixels,FALSE,FALSE)
        Assert.Equal(background,pixels[0])
        Assert.Equal(background,pixels[13*320])
        BasicFrameRenderer.RenderInto(frame,pixels,FALSE,TRUE)
        Assert.Equal(background,pixels[11*320])
        Assert.Equal(foreground,pixels[12*320])
        Assert.Equal(foreground,pixels[13*320+7])
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,FALSE)
        Assert.Equal(foreground,pixels[0])
        Assert.Equal(foreground,pixels[13*320])
    END METHOD

    [Fact];
    PUBLIC METHOD IndexedFramesKeepPixelsAndPaletteIndependent() AS VOID
        VAR mode := BasicDisplayMode{1,2,2,0,0,1}
        VAR indices := <BYTE>{0,1,2,1}
        VAR palette := <INT>{BasicVideoPalette.Ega[0],BasicVideoPalette.Ega[2],BasicVideoPalette.Ega[4]}
        VAR frame := BasicIndexedSnapshot{1,mode,0,0,indices,palette,0}
        indices[1] := 2
        palette[1] := BasicVideoPalette.Ega[1]
        VAR pixels := INT[]{4}
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,TRUE)
        Assert.Equal(<INT>{BasicVideoPalette.Ega[0],BasicVideoPalette.Ega[2],BasicVideoPalette.Ega[4],BasicVideoPalette.Ega[2]},pixels)
        VAR nextFrame := BasicIndexedSnapshot{2,mode,0,0,<BYTE>{0,1,2,1},palette,0}
        BasicFrameRenderer.RenderInto(nextFrame,pixels,TRUE,TRUE)
        Assert.Equal(BasicVideoPalette.Ega[1],pixels[1])
        Assert.Equal(BasicVideoPalette.Ega[2],frame:Palette[1])
    END METHOD

    [Fact];
    PUBLIC METHOD SnapshotRevisionsFollowPageAndGeometryChanges() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR first := terminal:CaptureSnapshot()
        Assert.True(session:SubmitLine("COLOR 12,3,2:LOCATE 4,5,1:PRINT CHR$(219);",CancellationToken.None))
        VAR second := terminal:CaptureSnapshot()
        Assert.True(second:Revision > first:Revision)
        Assert.Equal((BYTE)32,first:Characters[3*80+4])
        Assert.Equal((BYTE)219,second:Characters[3*80+4])
        Assert.Equal((BYTE)60,second:Attributes[3*80+4])
        Assert.True(session:SubmitLine("SCREEN 0,,1,0:LOCATE 2,3:PCOPY 0,1:SCREEN 0,,0,1",CancellationToken.None))
        VAR copied := terminal:CaptureSnapshot()
        Assert.Equal(1,copied:VisiblePage)
        Assert.Equal(1,copied:CursorRow)
        Assert.Equal(2,copied:CursorColumn)
        Assert.Equal((BYTE)219,copied:Characters[3*80+4])
        Assert.True(session:SubmitLine("WIDTH 40:CLS",CancellationToken.None))
        VAR resized := terminal:CaptureSnapshot()
        Assert.True(resized:Revision > copied:Revision)
        Assert.Equal(1000,resized:Characters:Length)
        Assert.Equal(2000,copied:Characters:Length)
        Assert.Equal((BYTE)219,copied:Characters[3*80+4])
    END METHOD
END CLASS
