USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS FunctionKeyTests
    [Fact];
    PUBLIC METHOD DefaultsAndCustomMacrosFeedBothKeyboardFunctions() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        VAR session := BasicSession{terminal}
        FKey(keyboard,2)
        Assert.Equal("R",terminal:Inkey(CancellationToken.None))
        Assert.Equal(e"UN\r",terminal:ReadFixed(3,CancellationToken.None))
        Assert.True(session:SubmitLine(e"KEY 1,\"ABC\"+CHR$(13)",CancellationToken.None))
        FKey(keyboard,1)
        Assert.Equal("A",terminal:Inkey(CancellationToken.None))
        Assert.Equal(e"BC\r",terminal:ReadFixed(3,CancellationToken.None))
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD MacroLimitNulTerminationAndUnassignedKeyEncoding() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("KEY 1,STRING$(20,65)",CancellationToken.None))
        FKey(keyboard,1)
        Assert.Equal(String{'A',15},terminal:ReadFixed(15,CancellationToken.None))
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
        Assert.True(session:SubmitLine(e"KEY 1,\"X\"+CHR$(0)+\"Y\"",CancellationToken.None))
        FKey(keyboard,1)
        Assert.Equal("X",terminal:Inkey(CancellationToken.None))
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
        Assert.True(session:SubmitLine(e"KEY 1,\"\"",CancellationToken.None))
        FKey(keyboard,1)
        Assert.Equal(<BYTE>{0,59},BasicText.Encode(terminal:Inkey(CancellationToken.None)))
        Assert.True(session:SubmitLine("CLEAR",CancellationToken.None))
        FKey(keyboard,1)
        Assert.Equal(<BYTE>{0,59},BasicText.Encode(terminal:Inkey(CancellationToken.None)))
    END METHOD

    [Fact];
    PUBLIC METHOD LabelsFollowWidthAndKeyDisplayWithoutMovingCursor() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        VAR session := BasicSession{terminal}
        VAR initial := terminal:CaptureSnapshot()
        Assert.Equal("1LIST",BasicText.Decode(initial:Characters:Skip(24*80):Take(5):ToArray()))
        Assert.Equal((BYTE)112,initial:Attributes[24*80+1])
        Assert.Equal("10SCREE",BasicText.Decode(initial:Characters:Skip(24*80+72):Take(7):ToArray()))
        Assert.True(session:SubmitLine(e"LOCATE 3,4:KEY 1,\"CUSTOM\"",CancellationToken.None))
        Assert.Equal(3,terminal:CursorRow)
        Assert.Equal(4,terminal:CursorColumn)
        Assert.Equal("1CUSTOM",BasicText.Decode(terminal:CaptureSnapshot():Characters:Skip(24*80):Take(7):ToArray()))
        Assert.True(session:SubmitLine("WIDTH 40",CancellationToken.None))
        keyboard:PostCharacter(20) // Label bank control, SCNDRV LABELK.
        keyboard:PostCharacter(13)
        terminal:ReadCommandLine(CancellationToken.None)
        Assert.Equal((BYTE)'6',terminal:CaptureSnapshot():Characters[24*40])
        Assert.True(session:SubmitLine("KEY OFF",CancellationToken.None))
        Assert.False(terminal:KeyDisplayVisible)
        Assert.All(terminal:CaptureSnapshot():Characters:Skip(24*40),{ character => Assert.Equal((BYTE)32,character) })
        Assert.True(session:SubmitLine("KEY ON",CancellationToken.None))
        Assert.True(terminal:KeyDisplayVisible)
    END METHOD

    [Fact];
    PUBLIC METHOD FunctionMacrosAndAltShortcutsEnterCommandsInScreenEditor() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        VAR runner := BasicInteractiveRunner{terminal}
        PostLine(keyboard,e"KEY 1,\"PRINT 7\"+CHR$(13)")
        FKey(keyboard,1)
        keyboard:Post(BasicKeyMap.FromKey((INT)'P',(CHAR)0,BasicKeyMap.AltModifier,0))
        PostLine(keyboard,"9")
        PostLine(keyboard,"SYSTEM")
        keyboard:Complete()
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains(" 7 "+Environment.NewLine,output:ToString())
        Assert.Contains(" 9 "+Environment.NewLine,output:ToString())
        Assert.DoesNotContain("Syntax error",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD KeyListDisplaysControlGlyphsWithoutExecutingThem() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"KEY 1,\"X\"+CHR$(13)+CHR$(8):KEY LIST",CancellationToken.None))
        VAR expected := BasicText.Decode(<BYTE>{70,49,32,88,27,254})+Environment.NewLine
        Assert.StartsWith(expected,output:ToString())
        VAR frame := terminal:CaptureSnapshot()
        Assert.Equal(<BYTE>{70,49,32,88,27,254},frame:Characters:Take(6):ToArray())
    END METHOD

    [Fact];
    PUBLIC METHOD KeyDisplayMacroAndListCompleteBeforeFinalSyntaxValidation() AS VOID
        // GWSTS KEYS, KEYON, KEYOF and KEYLST return after their side effects.
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("KEY OFF",cancel))
        Assert.False(session:SubmitLine("KEY ON PRINT",cancel))
        Assert.True(terminal:KeyDisplayVisible)
        Assert.False(session:SubmitLine(e"KEY 1,\"NEW\" PRINT",cancel))
        Assert.Equal("1NEW",BasicText.Decode(terminal:CaptureSnapshot():Characters:Skip(24*80):Take(4):ToArray()))
        FKey(keyboard,1)
        Assert.Equal("NEW",terminal:ReadFixed(3,cancel))
        Assert.False(session:SubmitLine("KEY OFF PRINT",cancel))
        Assert.False(terminal:KeyDisplayVisible)
        output:GetStringBuilder():Clear()
        Assert.False(session:SubmitLine("KEY LIST PRINT",cancel))
        Assert.StartsWith("F1 NEW"+Environment.NewLine,output:ToString())
        Assert.Contains("F10 ",output:ToString())
        Assert.EndsWith("Syntax error"+Environment.NewLine,output:ToString())
    END METHOD

    PRIVATE STATIC METHOD FKey(keyboard AS BasicKeyboardQueue, number AS INT) AS VOID
        keyboard:Post(BasicKeyMap.FromKey(0x70+number-1,(CHAR)0,0,0))
    END METHOD

    PRIVATE STATIC METHOD PostLine(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        FOREACH character AS BYTE IN BasicText.Encode(text)
            keyboard:PostCharacter(character)
        NEXT
        keyboard:PostCharacter(13)
    END METHOD
END CLASS
