USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS GraphicsScreenTests
    [Fact];
    PUBLIC METHOD ScreenSelectsRealIndexedPagesAndGraphicsText() AS VOID
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 9:KEY OFF:COLOR 4:PRINT \"A\";",CancellationToken.None))
        VAR first := (BasicIndexedSnapshot)publisher:Latest
        Assert.Equal(9,first:Mode:ScreenMode)
        Assert.Equal(640*350,first:Pixels:Length)
        Assert.Equal((BYTE)4,first:Pixels[2*640+3])
        Assert.Equal((BYTE)0,first:Pixels[2*640+2])
        Assert.Equal(65,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(0,terminal:ScreenValue(1,1,TRUE))
        Assert.True(session:SubmitLine(e"SCREEN ,,1,0:COLOR 10:PRINT \"B\";",CancellationToken.None))
        Assert.Equal(1,terminal:ActivePage)
        Assert.Equal(0,terminal:VisiblePage)
        Assert.Equal(66,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(65,terminal:VisibleScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("PCOPY 1,0",CancellationToken.None))
        Assert.Equal(66,terminal:VisibleScreenValue(1,1,FALSE))
        Assert.Equal((BYTE)4,first:Pixels[2*640+3])
        Assert.True(session:SubmitLine("SCREEN 0",CancellationToken.None))
        Assert.IsType<BasicTextSnapshot>(terminal:CaptureDisplaySnapshot())
        Assert.Equal(0,terminal:ActivePage)
        Assert.Equal(0,terminal:VisiblePage)
    END METHOD

    [Fact];
    PUBLIC METHOD PaletteChangesRecolorExistingPixelsAndText() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 9:KEY OFF:COLOR 4:PRINT CHR$(219);",CancellationToken.None))
        VAR original := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(BasicVideoPalette.Ega[4],original:Palette[4])
        Assert.True(session:SubmitLine("PALETTE 4,63",CancellationToken.None))
        VAR changed := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)4,changed:Pixels[0])
        Assert.Equal(-1,changed:Palette[4])
        Assert.Equal(BasicVideoPalette.Ega[4],original:Palette[4])
        Assert.True(session:SubmitLine("PALETTE 4,-1",CancellationToken.None))
        Assert.Equal(-1,terminal:CaptureDisplaySnapshot():Palette[4])
        Assert.False(session:SubmitLine("PALETTE 4,64",CancellationToken.None))
        Assert.Equal(-1,terminal:CaptureDisplaySnapshot():Palette[4])
        Assert.True(session:SubmitLine("PALETTE",CancellationToken.None))
        Assert.Equal(BasicVideoPalette.Ega[4],terminal:CaptureDisplaySnapshot():Palette[4])
        Assert.True(session:SubmitLine("SCREEN 0:COLOR 4:PRINT CHR$(219);:PALETTE 4,2",CancellationToken.None))
        VAR textFrame := terminal:CaptureSnapshot()
        Assert.Equal((BYTE)4,textFrame:Attributes[0])
        Assert.Equal(BasicVideoPalette.Ega[2],textFrame:ForegroundColor(textFrame:Attributes[0]))
    END METHOD

    [Fact];
    PUBLIC METHOD ScreenWidthAndAdapterSpecificColorRules() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 1:COLOR ,0",CancellationToken.None))
        Assert.Equal(BasicVideoPalette.Ega[2],terminal:CaptureDisplaySnapshot():Palette[1])
        Assert.True(session:SubmitLine("WIDTH 80",CancellationToken.None))
        Assert.Equal(2,terminal:Mode:ScreenMode)
        Assert.False(session:SubmitLine("COLOR 1",CancellationToken.None))
        Assert.True(session:SubmitLine("SCREEN 9,,1,0:WIDTH 40",CancellationToken.None))
        Assert.Equal(7,terminal:Mode:ScreenMode)
        Assert.False(session:SubmitLine("COLOR 4,",CancellationToken.None))
        Assert.Equal(15,terminal:Foreground)
        Assert.Equal(8,terminal:PageCount)
        Assert.False(session:SubmitLine("SCREEN 9,,2,0",CancellationToken.None))
        Assert.Equal(7,terminal:Mode:ScreenMode)
        VAR cga := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR cgaSession := BasicSession{cga}
        Assert.True(cgaSession:SubmitLine("SCREEN 1:COLOR ,0",CancellationToken.None))
        Assert.Equal(BasicVideoPalette.Ega[10],cga:CaptureDisplaySnapshot():Palette[1])
        Assert.False(cgaSession:SubmitLine("PALETTE 1,2",CancellationToken.None))
        Assert.False(cgaSession:SubmitLine("SCREEN 7",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD GraphicsScrollingAndClearUsePixelRows() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:LOCATE 1,1:PRINT \"H\";:VIEW PRINT 2 TO 3:PRINT \"A\":PRINT \"B\":PRINT \"C\";",CancellationToken.None))
        Assert.Equal(72,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(66,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal(67,terminal:ScreenValue(3,1,FALSE))
        Assert.True(session:SubmitLine("CLS 2",CancellationToken.None))
        Assert.Equal(72,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(32,terminal:ScreenValue(2,1,FALSE))
        Assert.True(session:SubmitLine("CLS",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,1,FALSE))
    END METHOD

    [Fact];
    PUBLIC METHOD ScreenTenPseudoColorsAndCursorArePresentationOnly() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.EgaMono}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 10:KEY OFF:COLOR 2:PRINT CHR$(219);:LOCATE 1,2,1:PALETTE 2,2",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        VAR pixels := INT[]{frame:Pixels:Length}
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,FALSE)
        Assert.Equal(BasicVideoPalette.MonoLevel(0),pixels[0])
        BasicFrameRenderer.RenderInto(frame,pixels,FALSE,FALSE)
        Assert.Equal(BasicVideoPalette.MonoLevel(2),pixels[0])
        BasicFrameRenderer.RenderInto(frame,pixels,FALSE,TRUE)
        Assert.Equal(BasicVideoPalette.MonoLevel(2),pixels[8])
        Assert.Equal((BYTE)0,frame:Pixels[8])
        Assert.False(session:SubmitLine("WIDTH 40",CancellationToken.None))
        Assert.Equal(10,terminal:Mode:ScreenMode)
    END METHOD

    [Fact];
    PUBLIC METHOD GraphicalCharacterQueriesReflectPixelChanges() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:LOCATE 3,3:PRINT \"A\";",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(3,3,FALSE))
        Assert.True(session:SubmitLine("PSET (16,16),15",CancellationToken.None))
        Assert.NotEqual(65,terminal:ScreenValue(3,3,FALSE))
        Assert.True(session:SubmitLine("PRESET (16,16)",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(3,3,FALSE))
    END METHOD
END CLASS
