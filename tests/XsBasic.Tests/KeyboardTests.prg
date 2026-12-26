USING System
USING System.IO
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS KeyboardTests
    [Fact];
    PUBLIC METHOD InkeyConsumesOneLogicalKeyAndUsesExtendedAscii() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
        keyboard:PostCharacter(0x82)
        keyboard:Post(BasicKeyMap.FromKey(0x25,(CHAR)0,0,0))
        keyboard:Post(BasicKeyMap.FromKey(0x72,(CHAR)0,BasicKeyMap.ControlModifier,0))
        Assert.Equal(<BYTE>{0x82},BasicText.Encode(terminal:Inkey(CancellationToken.None)))
        Assert.Equal(<BYTE>{0,0x4B},BasicText.Encode(terminal:Inkey(CancellationToken.None)))
        Assert.Equal(<BYTE>{0,0x60},BasicText.Encode(terminal:Inkey(CancellationToken.None)))
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD KeyboardFunctionsShareQueueAndFixedInputDoesNotEcho() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        VAR session := BasicSession{terminal}
        keyboard:PostCharacter(65)
        keyboard:Post(BasicKeyMap.FromKey(0x24,(CHAR)0,0,0))
        keyboard:PostCharacter(13)
        keyboard:PostCharacter(90)
        Assert.True(session:SubmitLine("A$=INKEY$:B$=INPUT $(2):C$=INKEY$",CancellationToken.None))
        Assert.Equal("",output:ToString())
        Assert.Equal((BYTE)32,terminal:CaptureSnapshot():Characters[0])
        Assert.True(session:SubmitLine("WRITE ASC(A$);LEN(B$);ASC(B$);ASC(RIGHT$(B$,1));ASC(C$)",CancellationToken.None))
        Assert.Equal("65,2,0,13,90"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StreamLineAndRawInputUseTheSameCursor() AS VOID
        USING VAR input := StringReader{e"AB12\r\nZ"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine("A$=INPUT$(2):LINE INPUT B$:C$=INKEY$:WRITE A$;B$;C$",CancellationToken.None))
        Assert.EndsWith(e"\"AB\",\"12\",\"Z\""+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD InputFunctionValidatesCountAndFileNumberAndReportsEof() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("A$=INPUT$(0)",CancellationToken.None))
        Assert.EndsWith("Illegal function call"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("A$=INPUT$(32768)",CancellationToken.None))
        Assert.EndsWith("Overflow"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("A$=INPUT$(1,#5)",CancellationToken.None))
        Assert.EndsWith("Bad file number"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("A$=INPUT$(1)",CancellationToken.None))
        Assert.EndsWith("Input past end"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD CancellationReachesInputInsideUserFunctionAndContRetriesStatement() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{BasicTextTerminal{keyboard,output,publisher}}
        Assert.True(session:SubmitLine("10 DEF FNA$(N)=INPUT$(N)",CancellationToken.None))
        Assert.True(session:SubmitLine(e"20 PRINT \"Waiting\":A$=FNA$(1):PRINT A$",CancellationToken.None))
        VAR worker := Task.Run<LOGIC>({ => session:SubmitLine("RUN",shutdown:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ => BasicText.Decode(((BasicTextSnapshot)publisher:Latest):Characters:ToArray()):StartsWith("Waiting",StringComparison.Ordinal) },TimeSpan.FromSeconds(5)))
            shutdown:Cancel()
            Assert.False(worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult())
        FINALLY
            shutdown:Cancel()
            worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
        END TRY
        keyboard:PostCharacter(90)
        Assert.True(session:SubmitLine("CONT",CancellationToken.None))
        Assert.Equal("Waiting"+Environment.NewLine+"Break in 20"+Environment.NewLine+"Z"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD PauseConsumesResumeKeyAndCanBeCancelled() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR cancellation := CancellationTokenSource{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        keyboard:Pause()
        keyboard:PostCharacter(65)
        keyboard:PostCharacter(66)
        Assert.Equal("B",terminal:Inkey(CancellationToken.None))
        keyboard:Pause()
        VAR worker := Task.Run({ => terminal:ReadFixed(1,cancellation:Token) })
        cancellation:Cancel()
        Assert.ThrowsAny<OperationCanceledException>({ => worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult() })
        keyboard:Complete()
    END METHOD
END CLASS
