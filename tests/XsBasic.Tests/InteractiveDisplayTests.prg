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
        Assert.Equal("XsBasic"+nl+"Ok"+nl+"X"+nl+"Ok"+nl+"10 PRINT 4"+nl+"Ok"+nl+"Syntax error"+nl+"Ok"+nl,output:ToString())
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
