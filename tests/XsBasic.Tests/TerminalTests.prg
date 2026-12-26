USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS TerminalTests
    [Fact];
    PUBLIC METHOD LocateColorAndScreenFunctionsShareState() AS VOID
        // GWSTS LOCATE/SCRENF and GIOSCN POS; SCREEN returns CP437 byte or attribute.
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"COLOR 18,9:LOCATE 3,5:PRINT \"X\";",CancellationToken.None))
        Assert.Equal(88,terminal:ScreenValue(3,5,FALSE))
        Assert.Equal(146,terminal:ScreenValue(3,5,TRUE))
        Assert.Equal(6,terminal:CursorColumn)
        Assert.Equal(3,terminal:CursorRow)
        Assert.True(session:SubmitLine("A=POS(0):B=CSRLIN:C=SCREEN(3,5):D=SCREEN(3,5,1):PRINT A;B;C;D",CancellationToken.None))
        Assert.Equal("X 6  3  88  146 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ViewScrollsOnlyWithinSelectedRows() AS VOID
        // VIEW PRINT restricts the scrolling region; text outside is retained.
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"LOCATE 1,1:PRINT \"H\";:VIEW PRINT 2 TO 3:PRINT \"A\":PRINT \"B\":PRINT \"C\";",CancellationToken.None))
        Assert.Equal(72,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(66,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal(67,terminal:ScreenValue(3,1,FALSE))
        Assert.True(session:SubmitLine("CLS 2",CancellationToken.None))
        Assert.Equal(72,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(32,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal(2,terminal:CursorRow)
    END METHOD

    [Fact];
    PUBLIC METHOD WidthAndDelayedWrapAffectCursorAndPrintZones() AS VOID
        // GIOSCN POS/SCNGPS and GWSTS GTLINE distinguish pending wrap from file column.
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("WIDTH 40:PRINT STRING$(40,65);",CancellationToken.None))
        Assert.Equal(40,terminal:Width)
        Assert.Equal(1,terminal:CursorColumn)
        Assert.Equal(2,terminal:CursorRow)
        Assert.Equal(65,terminal:ScreenValue(1,40,FALSE))
        Assert.True(session:SubmitLine(e"PRINT \"B\";",CancellationToken.None))
        Assert.Equal(66,terminal:ScreenValue(2,1,FALSE))
        Assert.True(session:SubmitLine("CLS",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,40,FALSE))
        Assert.True(session:SubmitLine(e"PRINT \"A\",\"B\",\"C\"",CancellationToken.None))
        Assert.EndsWith("A"+String{' ',13}+"B"+Environment.NewLine+"C"+Environment.NewLine,output:ToString())
    END METHOD
    [Fact];
    PUBLIC METHOD TextPagesAndCopyRespectActiveAndVisiblePage() AS VOID
        // Reference SCREEN and PCOPY: independent active and visible pages.
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"COLOR 14,1:PRINT \"A\";:SCREEN 0,,1,0:PRINT \"B\";",CancellationToken.None))
        Assert.Equal(66,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(65,terminal:VisibleScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("PCOPY 1,2:SCREEN 0,,0,2",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(66,terminal:VisibleScreenValue(1,1,FALSE))
        Assert.Equal(30,terminal:VisibleScreenValue(1,1,TRUE))
        Assert.Equal(2,terminal:CursorColumn)
        Assert.False(session:SubmitLine("SCREEN 0,,4,0",CancellationToken.None))
        Assert.Equal(0,terminal:ActivePage)
        Assert.Equal(2,terminal:VisiblePage)
    END METHOD
    [Fact];
    PUBLIC METHOD ScreenControlsFollowOriginalOutputFilter() AS VOID
        // GIOSCN SCNOL1 and SCNDRV CTLDSP; PRINT control-character table.
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"PRINT \"AB\";CHR$(8);",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,2,FALSE))
        Assert.Equal(2,terminal:CursorColumn)
        Assert.True(session:SubmitLine("PRINT CHR$(9);",CancellationToken.None))
        Assert.Equal(9,terminal:CursorColumn)
        Assert.True(session:SubmitLine("PRINT CHR$(13);CHR$(10);",CancellationToken.None))
        Assert.Equal(2,terminal:CursorRow)
        Assert.Equal(1,terminal:CursorColumn)
        Assert.True(session:SubmitLine("PRINT CHR$(12);",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(1,terminal:CursorRow)
    END METHOD
    [Fact];
    PUBLIC METHOD SnapshotPreservesVisiblePageAndPhysicalCursor() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("WIDTH 40:PRINT STRING$(40,65);",CancellationToken.None))
        VAR first := terminal:CaptureSnapshot()
        Assert.Equal(0,first:CursorRow)
        Assert.Equal(39,first:CursorColumn)
        Assert.Equal(1,terminal:CursorColumn)
        Assert.True(session:SubmitLine(e"SCREEN 0,,1,0:PRINT \"B\";",CancellationToken.None))
        VAR hiddenFrame := terminal:CaptureSnapshot()
        Assert.Equal(1,hiddenFrame:ActivePage)
        Assert.Equal(0,hiddenFrame:VisiblePage)
        Assert.Equal((BYTE)65,hiddenFrame:Characters[0])
        Assert.True(session:SubmitLine("PCOPY 1,0",CancellationToken.None))
        Assert.Equal((BYTE)66,terminal:CaptureSnapshot():Characters[0])
        Assert.Equal((BYTE)65,first:Characters[0])
        Assert.True(session:SubmitLine("WIDTH 80",CancellationToken.None))
        Assert.Equal(1000,first:Characters:Length)
    END METHOD
END CLASS
