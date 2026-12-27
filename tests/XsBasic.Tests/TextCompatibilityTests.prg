USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS TextCompatibilityTests
    [Fact];
    PUBLIC METHOD ScreenColorburstChangeClearsOnlyOldAndNewPages() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 0,,2,2:PRINT \"THIRD\";:SCREEN 0,,0,0:PRINT \"OLD\";:SCREEN 0,,1,1:PRINT \"NEW\";",CancellationToken.None))
        Assert.True(session:SubmitLine("SCREEN 0,,0,0:SCREEN 0,1,1,1",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("SCREEN 0,,0,0",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("SCREEN 0,,2,2",CancellationToken.None))
        Assert.Equal(84,terminal:ScreenValue(1,1,FALSE))
        Assert.False(session:SubmitLine("SCREEN ,,,",CancellationToken.None))
        Assert.Equal(2,terminal:ActivePage)
    END METHOD

    [Fact];
    PUBLIC METHOD WidthLiteralAndParenthesizedExpressionResetDefaultView() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("VIEW PRINT 3 TO 8:WIDTH (20+20),25",CancellationToken.None))
        Assert.Equal(40,terminal:Width)
        Assert.Equal(1,terminal:TopRow)
        Assert.Equal(24,terminal:BottomRow)
        Assert.Equal(1,terminal:CursorRow)
        Assert.True(session:SubmitLine("A=80",CancellationToken.None))
        Assert.False(session:SubmitLine("WIDTH A",CancellationToken.None))
        Assert.Equal(40,terminal:Width)
        Assert.True(session:SubmitLine("WIDTH (A):WIDTH ,25,",CancellationToken.None))
        Assert.Equal(80,terminal:Width)
        Assert.False(session:SubmitLine("WIDTH 40,24",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD WidthChangeResetsTheCgaBorderColor() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("KEY OFF:COLOR 7,1,4:DEF SEG=0:IF PEEK(&H466)<>4 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("WIDTH 40:IF PEEK(&H466)<>0 THEN ERROR 5",cancel))
        Assert.Equal(0,terminal:Border)
        Assert.Equal(1,terminal:Background)
        Assert.Equal(BasicVideoPalette.Ega[0],terminal:CaptureSnapshot():BorderColor)
    END METHOD

    [Fact];
    PUBLIC METHOD LocateDefaultsTheStopScanlineOnlyWhenStartIsSupplied() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("LOCATE 1,1,1,4,5:DEF SEG=0:IF PEEK(&H460)<>5 OR PEEK(&H461)<>4 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("LOCATE ,,,3:IF PEEK(&H460)<>3 OR PEEK(&H461)<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("LOCATE ,,,,6:LOCATE:IF PEEK(&H460)<>6 OR PEEK(&H461)<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("LOCATE ,,,2,:IF PEEK(&H460)<>2 OR PEEK(&H461)<>2 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("LOCATE ,,,32",cancel))
        Assert.Equal(2,terminal:CursorStart)
        Assert.Equal(2,terminal:CursorEnd)
        Assert.True(session:SubmitLine("SCREEN 7:LOCATE 2,3,1,4,5",cancel))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.False(frame:CursorVisible)
        Assert.Equal(2,terminal:CursorRow)
        Assert.Equal(3,terminal:CursorColumn)
    END METHOD

    [Fact];
    PUBLIC METHOD KeyOffAllowsStatusRowOutputWithoutScrolling() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.False(session:SubmitLine("LOCATE 25,1",CancellationToken.None))
        Assert.False(session:SubmitLine("A=SCREEN(25,1)",CancellationToken.None))
        Assert.True(session:SubmitLine(e"KEY OFF:LOCATE 25,80:PRINT \"A\";:PRINT \"B\";",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(25,80,FALSE))
        Assert.Equal(32,terminal:ScreenValue(25,1,FALSE))
        Assert.True(session:SubmitLine("A=SCREEN(25,80)",CancellationToken.None))
        Assert.True(session:SubmitLine("KEY ON",CancellationToken.None))
        Assert.Equal(24,terminal:CursorRow)
        Assert.Equal((BYTE)'1',terminal:CaptureSnapshot():Characters[24*80])
    END METHOD

    [Fact];
    PUBLIC METHOD ScreenQueriesValidateViewAndReferenceParameterErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("VIEW PRINT 3 TO 7",CancellationToken.None))
        Assert.False(session:SubmitLine("A=SCREEN(2,1)",CancellationToken.None))
        Assert.EndsWith("Illegal function call"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("A=SCREEN(3,1,)",CancellationToken.None))
        Assert.EndsWith("Illegal function call"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine(e"A=SCREEN(3,\"X\")",CancellationToken.None))
        Assert.EndsWith("Type mismatch"+Environment.NewLine,output:ToString())
        Assert.True(session:SubmitLine("A=SCREEN(3,1,1):VIEW PRINT",CancellationToken.None))
        Assert.Equal(1,terminal:TopRow)
    END METHOD

    [Fact];
    PUBLIC METHOD TabMovesWithoutErasingAndBellDoesNotConsumeCell() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        LOCAL bells := 0 AS INT
        terminal:BellHandler := { =>
            bells++
        }
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"PRINT \"ABCDEFGHI\";:LOCATE 1,2:PRINT CHR$(9);CHR$(7);",CancellationToken.None))
        Assert.Equal(9,terminal:CursorColumn)
        Assert.Equal(1,bells)
        Assert.Equal(66,terminal:ScreenValue(1,2,FALSE))
        Assert.Equal(72,terminal:ScreenValue(1,8,FALSE))
        Assert.Equal(73,terminal:ScreenValue(1,9,FALSE))
    END METHOD

    [Fact];
    PUBLIC METHOD ClsModesAndColorPreserveCellsOutsideTheirScope() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"COLOR 14,1:PRINT \"A\";:VIEW PRINT 2 TO 3:PRINT \"B\";:COLOR 10,4:CLS 1",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(30,terminal:ScreenValue(1,1,TRUE))
        Assert.Equal(66,terminal:ScreenValue(2,1,FALSE))
        Assert.True(session:SubmitLine("CLS 2",CancellationToken.None))
        Assert.Equal(65,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(32,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal(74,terminal:ScreenValue(2,1,TRUE))
        Assert.True(session:SubmitLine("CLS 0",CancellationToken.None))
        Assert.Equal(32,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal((BYTE)'1',terminal:CaptureSnapshot():Characters[24*80])
    END METHOD
END CLASS
