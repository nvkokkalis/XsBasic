USING System
USING System.IO
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS DisplayTestClock INHERIT TimeProvider
    PRIVATE _ticks AS INT64

    PUBLIC OVERRIDE PROPERTY TimestampFrequency AS INT64 => TimeSpan.TicksPerSecond

    PUBLIC OVERRIDE METHOD GetTimestamp() AS INT64
        RETURN _ticks
    END METHOD

    PUBLIC METHOD Advance(milliseconds AS INT) AS VOID
        _ticks += milliseconds*TimeSpan.TicksPerMillisecond
    END METHOD
END CLASS

PUBLIC CLASS InteractiveDisplayTests
    [Fact];
    PUBLIC METHOD PublicationCoalescesChangesAndForcesLatestFrameOnDemand() AS VOID
        VAR clock := DisplayTestClock{}
        VAR publisher := BasicDisplayPublisher{clock}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
        VAR initial := (BasicTextSnapshot)publisher:Latest
        terminal:WriteText("A")
        clock:Advance(33)
        terminal:PublishSnapshot(FALSE)
        Assert.Same(initial,publisher:Latest)
        clock:Advance(1)
        terminal:PublishSnapshot(FALSE)
        VAR published := (BasicTextSnapshot)publisher:Latest
        Assert.NotSame(initial,published)
        Assert.Equal((BYTE)32,initial:Characters[0])
        Assert.Equal((BYTE)65,published:Characters[0])
        terminal:WriteText("B")
        Assert.Same(published,publisher:Latest)
        terminal:PublishSnapshot(TRUE)
        VAR forced := (BasicTextSnapshot)publisher:Latest
        Assert.Equal((BYTE)66,forced:Characters[1])
        terminal:PublishSnapshot(TRUE)
        Assert.Same(forced,publisher:Latest)
        terminal:SetWidth(40)
        Assert.Equal(320,publisher:Latest:Mode:PixelWidth)
        Assert.Equal(640,forced:Mode:PixelWidth)
    END METHOD

    [Fact];
    PUBLIC METHOD KeyboardEchoPreservesBytesAndBackspaceAcrossWrappedRows() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher}
        terminal:SetWidth(40)
        terminal:Locate(1,39,0,6,7)
        FOREACH code AS BYTE IN <BYTE>{65,66,67,8,8,0x82,13}
            Assert.True(keyboard:PostCharacter(code))
        NEXT
        Assert.Equal(BasicText.Decode(<BYTE>{65,0x82}),terminal:ReadLine())
        VAR frame := (BasicTextSnapshot)publisher:Latest
        Assert.Equal((BYTE)65,frame:Characters[38])
        Assert.Equal((BYTE)0x82,frame:Characters[39])
        Assert.Equal((BYTE)32,frame:Characters[40])
        Assert.False(frame:CursorVisible)
        keyboard:Complete()
        Assert.Null(terminal:ReadLine())
        Assert.False(keyboard:PostCharacter(65))
    END METHOD

    [Fact];
    PUBLIC METHOD StreamRunnerPrintsReadyOnlyAfterCommandsAndEditErrors() AS VOID
        USING VAR input := StringReader{e"PRINT \"X\";\n10 PRINT 4\nLIST\n\n65530 PRINT 1\nSYSTEM\n"}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{input,output}}
        runner:Run(NULL,CancellationToken.None)
        VAR nl := Environment.NewLine
        Assert.Equal(BasicProductInfo.StartupBanner+nl+"Ok"+nl+"X"+nl+"Ok"+nl+"10 PRINT 4"+nl+"Ok"+nl+"Syntax error"+nl+"Ok"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD HostVersionFlagRequiresStandaloneOption() AS VOID
        VAR options := BasicHostOptions{<STRING>{"--version"}}
        Assert.True(options:ShowVersion)
        Assert.False(options:ListCodePages)
        Assert.False(BasicHostOptions{<STRING>{}}:ShowVersion)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--version","program.bas"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--list-codepages","--version"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--version","--version"}} })
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidLineInputLeavesFollowingInteractiveCommandsAvailable() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        USING VAR spool := MemoryStream{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        USING VAR runner := BasicInteractiveRunner{terminal,BasicPrinters{spool}}
        PostLine(keyboard,e"LINE INPUT \"Number\";N%")
        PostLine(keyboard,e"LPRINT \"NEXT\"")
        PostLine(keyboard,"DIM A$(0)")
        PostLine(keyboard,e"LINE INPUT \"Array\";A$(1)")
        PostLine(keyboard,e"LPRINT \"AFTER\"")
        PostLine(keyboard,"LINE INPUT C$ 123")
        PostLine(keyboard,"PAYLOAD")
        PostLine(keyboard,"LPRINT C$")
        PostLine(keyboard,"SYSTEM")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            WaitForWorker(worker)
            Assert.Equal(0,runner:ExitCode)
            Assert.Equal(BasicText.Encode(e"NEXT\r\nAFTER\r\nPAYLOAD\r\n"),spool:ToArray())
        FINALLY
            shutdown:Cancel()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InputPublishesPromptAndBreakAllowsContinuation() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher}
        VAR runner := BasicInteractiveRunner{terminal}
        PostLine(keyboard,e"10 CLS:INPUT \"Value: \",A%:PRINT A%")
        PostLine(keyboard,"20 END")
        PostLine(keyboard,"RUN")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            // The input prompt must be visible while the interpreter is blocked.
            Assert.True(WaitForText(publisher,"Value: ",TRUE,TRUE))
            runner:RequestBreak()
            Assert.True(WaitForText(publisher,"Break in 10",TRUE,FALSE))
            PostLine(keyboard,"CONT")
            PostLine(keyboard,"42")
            PostLine(keyboard,"SYSTEM")
            WaitForWorker(worker)
            VAR frame := (BasicTextSnapshot)publisher:Latest
            Assert.Contains("Value: 42",FrameText(frame))
            Assert.Contains(" 42 ",FrameText(frame))
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD BreakInterruptsBusyProgramAndReturnsToCommandInput() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,TextWriter.Null,publisher}}
        PostLine(keyboard,e"10 CLS:PRINT \"Running\":WHILE -1:WEND")
        PostLine(keyboard,"RUN")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(WaitForText(publisher,"Running",FALSE,TRUE))
            runner:RequestBreak()
            Assert.True(WaitForText(publisher,"Break in 10",TRUE,FALSE))
            PostLine(keyboard,"SYSTEM")
            WaitForWorker(worker)
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD LifetimeCancellationReleasesIdleCommandInput() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,TextWriter.Null,publisher}}
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(WaitForText(publisher,"Ok",TRUE,FALSE))
        FINALLY
            shutdown:Cancel()
            WaitForWorker(worker)
        END TRY
        Assert.False(((BasicTextSnapshot)publisher:Latest):CursorVisible)
    END METHOD

    [Fact];
    PUBLIC METHOD GraphicsProgramAcceptsEditedInputAndPreservesDrawing() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher}
        VAR runner := BasicInteractiveRunner{terminal}
        PostLine(keyboard,e"10 SCREEN 7:KEY OFF:LINE (50,50)-(60,60),2,BF:INPUT \"Value: \",A%")
        PostLine(keyboard,"20 PSET (70,70),A%:END")
        PostLine(keyboard,"RUN")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicIndexedSnapshot
                RETURN frame != NULL .AND. frame:CursorVisible .AND. frame:Pixels[55*320+55] == 2
            },TimeSpan.FromSeconds(5)))
            VAR inputFrame := (BasicIndexedSnapshot)publisher:Latest
            Assert.False(inputFrame:CursorBlinks)
            Assert.Equal(0,inputFrame:CursorStart)
            Assert.Equal(inputFrame:Mode:CellHeight-1,inputFrame:CursorEnd)
            Assert.True(keyboard:PostCharacter((BYTE)'9'))
            Assert.True(keyboard:PostCharacter(8))
            PostLine(keyboard,"4")
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicIndexedSnapshot
                RETURN frame != NULL .AND. frame:CursorVisible .AND. frame:Pixels[70*320+70] == 4
            },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"SYSTEM")
            WaitForWorker(worker)
            VAR finalFrame := (BasicIndexedSnapshot)publisher:Latest
            Assert.Equal((BYTE)2,finalFrame:Pixels[55*320+55])
            Assert.Equal((BYTE)4,finalFrame:Pixels[70*320+70])
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD TextEditorRestoresCustomCursorShapeAfterInsertMode() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR cancellation := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher}
        USING VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("KEY OFF:LOCATE 1,1,0,3,5",CancellationToken.None))
        VAR worker := Task.Run({ => session:SubmitLine("LINE INPUT ;A$",cancellation:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicTextSnapshot
                RETURN frame != NULL .AND. frame:CursorVisible .AND. frame:CursorStart == 3 .AND. frame:CursorEnd == 5
            },TimeSpan.FromSeconds(5)))
            Assert.True(keyboard:Post(BasicKeyStroke{0,0x52,0}))
            Assert.True(SpinWait.SpinUntil({ => ((BasicTextSnapshot)publisher:Latest):CursorStart != 3 },TimeSpan.FromSeconds(5)))
            Assert.True(keyboard:Post(BasicKeyStroke{0,0x52,0}))
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := (BasicTextSnapshot)publisher:Latest
                RETURN frame:CursorStart == 3 .AND. frame:CursorEnd == 5
            },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"OK")
            Assert.True(worker:Wait(TimeSpan.FromSeconds(5)))
            Assert.True(worker:Result)
            Assert.False(((BasicTextSnapshot)publisher:Latest):CursorVisible)
            Assert.Equal(3,terminal:CursorStart)
            Assert.Equal(5,terminal:CursorEnd)
        FINALLY
            cancellation:Cancel()
            keyboard:Complete()
            worker:Wait(TimeSpan.FromSeconds(5))
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CancellationInterruptsPaintWithinALongDrawMacro() AS VOID
        USING VAR cancellation := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
        VAR session := BasicSession{terminal}
        VAR repeated := ""
        FOR VAR index := 1 UPTO 40
            repeated += "XA$;"
        NEXT
        Assert.True(session:SubmitLine("10 SCREEN 9:KEY OFF",CancellationToken.None))
        Assert.True(session:SubmitLine(e"20 A$=\"BM100,100P2,15P3,15\":B$=\""+repeated+e"\"",CancellationToken.None))
        Assert.True(session:SubmitLine("30 DRAW B$",CancellationToken.None))
        VAR worker := Task.Run({ => session:SubmitLine("RUN",cancellation:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicIndexedSnapshot
                RETURN frame != NULL .AND. frame:Pixels[100*640+100] != 0
            },TimeSpan.FromSeconds(5)))
            cancellation:Cancel()
            Assert.True(worker:Wait(TimeSpan.FromSeconds(5)))
            Assert.False(worker:Result)
            Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
            Assert.True(session:SubmitLine("SCREEN 0:PRINT 123",CancellationToken.None))
            Assert.IsType<BasicTextSnapshot>(publisher:Latest)
        FINALLY
            cancellation:Cancel()
            Assert.True(worker:Wait(TimeSpan.FromSeconds(5)))
        END TRY
    END METHOD

    PRIVATE STATIC METHOD FrameText(frame AS BasicTextSnapshot) AS STRING
        RETURN BasicText.Decode(frame:Characters:ToArray())
    END METHOD

    PRIVATE STATIC METHOD WaitForText(publisher AS BasicDisplayPublisher, text AS STRING, editing AS LOGIC, atStart AS LOGIC) AS LOGIC
        RETURN SpinWait.SpinUntil({ =>
            VAR frame := publisher:Latest ASTYPE BasicTextSnapshot
            IF frame == NULL .OR. frame:CursorVisible != editing
                RETURN FALSE
            ENDIF
            VAR contents := FrameText(frame)
            RETURN IIF(atStart,contents:StartsWith(text,StringComparison.Ordinal),contents:Contains(text,StringComparison.Ordinal))
        },TimeSpan.FromSeconds(5))
    END METHOD

    PRIVATE STATIC METHOD WaitForWorker(worker AS Task) AS VOID
        worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
    END METHOD

    PRIVATE STATIC METHOD PostLine(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        FOREACH code AS BYTE IN BasicText.Encode(text)
            Assert.True(keyboard:PostCharacter(code))
        NEXT
        Assert.True(keyboard:PostCharacter(13))
    END METHOD
END CLASS
