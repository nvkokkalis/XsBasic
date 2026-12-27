USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ScreenEditorTests
    [Fact];
    PUBLIC METHOD PhysicalBodyLayoutMapsSoftLineFeedsAndPromptColumns() AS VOID
        VAR layout := BasicEditorLineLayout{e"ABC\nDE",10,2}
        Assert.Equal("ABC     DE",layout:DisplayCells)
        Assert.Equal(2,layout:RowCount)
        Assert.Equal(3,layout:CellOffset(3))
        Assert.Equal(8,layout:CellOffset(4))
        Assert.Equal(0,layout:ColumnAt(4))
        Assert.Equal(3,layout:PhysicalEnd(1))
        Assert.Equal(6,layout:PhysicalEnd(4))
        Assert.Equal(3,layout:OffsetAtCell(7))
        Assert.Equal(4,layout:OffsetAtCell(8))
        Assert.Equal(6,layout:OffsetAtCell(100))
    END METHOD

    [Fact];
    PUBLIC METHOD PhysicalBodyLayoutWrapsAFullRowBeforeItsLineFeedCell() AS VOID
        VAR layout := BasicEditorLineLayout{e"ABC\nZ",5,2}
        Assert.Equal("ABC     Z",layout:DisplayCells)
        Assert.Equal(3,layout:RowCount)
        Assert.Equal(3,layout:CellOffset(3))
        Assert.Equal(8,layout:CellOffset(4))
        Assert.Equal(3,layout:PhysicalEnd(3))
        Assert.Equal(3,layout:OffsetAtCell(4))
    END METHOD

    [Theory];
    [InlineData(0,40)];
    [InlineData(0,80)];
    [InlineData(7,40)];
    [InlineData(8,80)];
    PUBLIC METHOD OverwriteLineFeedAppendsAtThePhysicalRowEnd(mode AS INT, width AS INT) AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SelectScreen(mode,0,0,0)
        IF mode == 0
            terminal:SetWidth(width)
        ENDIF
        Assert.Equal(width,terminal:Width)
        PostText(keyboard,"ABCDE")
        Key(keyboard,0x4B)
        Key(keyboard,0x4B)
        keyboard:PostCharacter(10)
        PostText(keyboard,"X")
        keyboard:PostCharacter(13)
        // SCNDRV LFED30 appends the LF at the physical line's end.
        Assert.Equal(e"ABCDE\nX",terminal:ReadCommandLine(CancellationToken.None))
        Assert.Equal(69,terminal:ScreenValue(1,5,FALSE))
        Assert.Equal(88,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal(2,terminal:CursorRow)
        Assert.Equal(2,terminal:CursorColumn)
    END METHOD

    [Fact];
    PUBLIC METHOD InsertLineFeedSplitsTheExistingTextAndOverwriteReusesIt() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        PostText(keyboard,"ABCDE")
        Key(keyboard,0x4B)
        Key(keyboard,0x4B)
        Key(keyboard,0x52)
        keyboard:PostCharacter(10)
        PostText(keyboard,"X")
        keyboard:PostCharacter(13)
        Assert.Equal(e"ABC\nXDE",terminal:ReadCommandLine(CancellationToken.None))
        Key(keyboard,0x47)
        keyboard:PostCharacter(10)
        PostText(keyboard,"Y")
        keyboard:PostCharacter(13)
        Assert.Equal(e"ABC\nYDE",terminal:ReadCommandLine(CancellationToken.None))
        Assert.Equal(89,terminal:ScreenValue(2,1,FALSE))
    END METHOD

    [Theory];
    [InlineData(0,40)];
    [InlineData(0,80)];
    [InlineData(7,40)];
    [InlineData(8,80)];
    PUBLIC METHOD InsertTabMovesFollowingTextAndPreservesTheInputPrompt(mode AS INT, width AS INT) AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SelectScreen(mode,0,0,0)
        IF mode == 0
            terminal:SetWidth(width)
        ENDIF
        terminal:WriteText("P: ")
        PostText(keyboard,"ABCDE")
        Key(keyboard,0x4B)
        Key(keyboard,0x4B)
        Key(keyboard,0x52)
        keyboard:PostCharacter(9)
        PostText(keyboard,"X")
        keyboard:PostCharacter(13)
        Assert.Equal("ABC  XDE",terminal:ReadLine())
        Assert.Equal(80,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(32,terminal:ScreenValue(1,7,FALSE))
        Assert.Equal(88,terminal:ScreenValue(1,9,FALSE))
        Assert.Equal(69,terminal:ScreenValue(1,11,FALSE))
    END METHOD

    [Fact];
    PUBLIC METHOD EditorBellResetsInsertMode() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        LOCAL rings := 0 AS INT
        terminal:BellHandler := { => rings++ }
        PostText(keyboard,"ABCDE")
        Key(keyboard,0x4B)
        Key(keyboard,0x4B)
        Key(keyboard,0x52)
        keyboard:PostCharacter(7)
        PostText(keyboard,"X")
        keyboard:PostCharacter(13)
        // SCNDRV CTLITB includes the bell among insert-cancelling controls.
        Assert.Equal("ABCXE",terminal:ReadCommandLine(CancellationToken.None))
        Assert.Equal(1,rings)
    END METHOD

    [Theory];
    [InlineData(40,FALSE)];
    [InlineData(80,FALSE)];
    [InlineData(40,TRUE)];
    [InlineData(80,TRUE)];
    PUBLIC METHOD FullRowLineFeedKeepsItsOwnTerminatorRow(width AS INT, scroll AS LOGIC) AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SetWidth(width)
        IF scroll
            terminal:Locate(terminal:BottomRow,1,0,6,7)
        ENDIF
        PostText(keyboard,String{'A',width})
        keyboard:PostCharacter(10)
        PostText(keyboard,"B")
        keyboard:PostCharacter(13)
        // LFWRAP reserves a cell for the continuation after a full row.
        Assert.Equal(String{'A',width}+e"\nB",terminal:ReadCommandLine(CancellationToken.None))
        VAR finalRow := IIF(scroll,terminal:BottomRow,3)
        Assert.Equal(finalRow,terminal:CursorRow)
        Assert.Equal(65,terminal:ScreenValue(finalRow-2,width,FALSE))
        Assert.Equal(32,terminal:ScreenValue(finalRow-1,1,FALSE))
        Assert.Equal(66,terminal:ScreenValue(finalRow,1,FALSE))
    END METHOD

    [Fact];
    PUBLIC METHOD PrintedFullRowContinuationCanBeEditedAsOneLogicalLine() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SetWidth(40)
        terminal:WriteText(String{'A',40}+e"\nB")
        Assert.Equal(3,terminal:CursorRow)
        keyboard:PostCharacter(13)
        Assert.Equal(String{'A',40}+e"\nB",terminal:ReadCommandLine(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD EditorInsertDeleteAndWordMotionPreserveProgramPrompt() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:WriteText("Value: ")
        PostText(keyboard,"AC")
        Key(keyboard,0x4B) // Left
        Key(keyboard,0x52) // Insert
        PostText(keyboard,"B")
        Key(keyboard,0x53) // Delete C
        PostText(keyboard,"D")
        Key(keyboard,0x47) // Home is bounded by the input start.
        Key(keyboard,0x4D) // Right, cancel insert mode
        PostText(keyboard,"X")
        keyboard:PostCharacter(13)
        Assert.Equal("AXD",terminal:ReadLine())
        Assert.Equal("Value: AXD",BasicText.Decode(terminal:CaptureSnapshot():Characters:Take(10):ToArray()))
    END METHOD

    [Fact];
    PUBLIC METHOD EditableLogicalLineIncludesPreviouslyPrintedWrappedText() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SetWidth(40)
        terminal:WriteText(String{'A',40}+"BC")
        terminal:NewLine()
        terminal:Locate(2,2,0,6,7)
        Key(keyboard,0x4B) // Move to first character of continuation row.
        Key(keyboard,0x52)
        PostText(keyboard,"X")
        Key(keyboard,0x53) // Delete B.
        keyboard:PostCharacter(13)
        Assert.Equal(String{'A',40}+"XC",terminal:ReadCommandLine(CancellationToken.None))
        Assert.Equal((BYTE)88,terminal:CaptureSnapshot():Characters[40])
        Assert.Equal((BYTE)67,terminal:CaptureSnapshot():Characters[41])
    END METHOD

    [Fact];
    PUBLIC METHOD ReadLogicalLineKeepsExplicitLfAndWrapMetadataAcrossPageCopy() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SetWidth(40)
        PostText(keyboard,"AB")
        keyboard:PostCharacter(10)
        PostText(keyboard,"CD")
        keyboard:PostCharacter(13)
        Assert.Equal(e"AB\nCD",terminal:ReadLine())
        terminal:CopyPage(0,1)
        terminal:SelectTextScreen(0,0,1,1)
        terminal:Locate(2,1,0,6,7)
        keyboard:PostCharacter(13)
        Assert.Equal(e"AB\nCD",terminal:ReadCommandLine(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD LogicalLineLimitAndScrollingPreserveCompleteInput() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:SetWidth(40)
        terminal:Locate(24,1,0,6,7)
        PostText(keyboard,String{'Q',255}+"X")
        keyboard:PostCharacter(13)
        Assert.Equal(String{'Q',255},terminal:ReadLine())
        Assert.Equal(24,terminal:CursorRow)
        Assert.Equal(16,terminal:CursorColumn)
        Assert.Equal((BYTE)81,terminal:CaptureSnapshot():Characters[17*40])
    END METHOD

    [Fact];
    PUBLIC METHOD EditDotDisplaysStoredLineAndAcceptsReplacementFromScreen() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}}
        PostLine(keyboard,e"10 PRINT \"OLD\"")
        PostLine(keyboard,"EDIT .")
        Key(keyboard,0x4F) // End
        Key(keyboard,0x4B) // Left of closing quote
        Key(keyboard,0x73) // Ctrl+Left, start of OLD
        PostText(keyboard,"NEW")
        keyboard:PostCharacter(13)
        PostLine(keyboard,"RUN")
        PostLine(keyboard,"SYSTEM")
        keyboard:Complete()
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains(e"10 PRINT \"OLD\"",output:ToString())
        Assert.Contains("NEW"+Environment.NewLine,output:ToString())
        Assert.DoesNotContain("Syntax error",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD SyntaxErrorReturnsToOffendingStoredLine() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}}
        PostLine(keyboard,"10 LET A")
        PostLine(keyboard,"RUN")
        PostLine(keyboard,"=7")
        PostLine(keyboard,"RUN")
        PostLine(keyboard,"PRINT A")
        PostLine(keyboard,"SYSTEM")
        keyboard:Complete()
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains("Syntax error in 10",output:ToString())
        Assert.Contains("10 LET A",output:ToString())
        Assert.Contains(" 7 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ExplicitLineFeedInNumberedLineIsWhitespaceDuringExecution() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"10 PRINT 1+\n2",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 3 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD EditorLineFeedSurvivesDosAsciiRoundTrip() AS VOID
        VAR program := BasicProgram{}
        Assert.True(program:TryEdit(e"10 PRINT 1+\n2"))
        Assert.True(program:TryEdit(e"20 IF A THEN\n100 ELSE PRINT 2"))
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString()+".BAS")
        TRY
            BasicProgramCodec.SaveAscii(program,filename)
            VAR loaded := BasicProgramCodec.Load(filename)
            Assert.Equal(e"PRINT 1+\n2",loaded:GetLine(10):Source)
            Assert.Equal(e"IF A THEN\n100 ELSE PRINT 2",loaded:GetLine(20):Source)
            Assert.Null(loaded:GetLine(100))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CommandEditorCanNavigateToPreviouslyDisplayedLine() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        terminal:WriteText(e"10 PRINT \"OLD\"")
        terminal:NewLine()
        terminal:WriteText("Ok")
        terminal:NewLine()
        Key(keyboard,0x48)
        Key(keyboard,0x48)
        Key(keyboard,0x4F)
        Key(keyboard,0x4B)
        Key(keyboard,0x73)
        PostText(keyboard,"NEW")
        keyboard:PostCharacter(13)
        Assert.Equal(e"10 PRINT \"NEW\"",terminal:ReadCommandLine(CancellationToken.None))
    END METHOD

    PRIVATE STATIC METHOD Key(keyboard AS BasicKeyboardQueue, code AS BYTE) AS VOID
        Assert.True(keyboard:Post(BasicKeyStroke{0,code,0,code}))
    END METHOD

    PRIVATE STATIC METHOD PostText(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        FOREACH character AS BYTE IN BasicText.Encode(text)
            Assert.True(keyboard:PostCharacter(character))
        NEXT
    END METHOD

    PRIVATE STATIC METHOD PostLine(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        PostText(keyboard,text)
        keyboard:PostCharacter(13)
    END METHOD
END CLASS
