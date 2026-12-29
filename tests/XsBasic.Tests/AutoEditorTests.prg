USING System
USING System.IO
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS AutoEditorTests
    [Fact];
    PUBLIC METHOD AutoPreservesExistingLinesWhenTheTokenizerDiscardsInput() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Submit(session,e"10 PRINT \"KEEP\"")
        Submit(session,"AUTO 10,5")
        Submit(session,"10*"+BasicText.Decode(<BYTE>{130}))
        Submit(session,"15 "+BasicText.Decode(<BYTE>{1}))
        Submit(session,e"20 PRINT \"NEW\"")
        USING VAR cancellation := CancellationTokenSource{}
        cancellation:Cancel()
        Assert.False(session:SubmitLine("",cancellation:Token))
        Submit(session,"LIST")
        Submit(session,"RUN")
        VAR nl := Environment.NewLine
        Assert.Equal(e"10 PRINT \"KEEP\""+nl+e"20 PRINT \"NEW\""+nl+"KEEP"+nl+"NEW"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD AutoWithoutArgumentsAndExplicitStartUseDefaultIncrement() AS VOID
        VAR script := e"AUTO\nPRINT \"A\"\n"+((CHAR)3):ToString()+e"\nAUTO 30\nPRINT \"B\"\n"+((CHAR)3):ToString()+e"\nLIST\nSYSTEM\n"
        USING VAR input := StringReader{script}
        USING VAR output := StringWriter{}
        USING VAR runner := BasicInteractiveRunner{BasicTextTerminal{input,output}}
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains("20 "+Environment.NewLine,output:ToString())
        Assert.Contains("40 "+Environment.NewLine,output:ToString())
        Assert.Contains(e"10 PRINT \"A\"",output:ToString())
        Assert.Contains(e"30 PRINT \"B\"",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StreamAutoPreservesExistingLinesAndRemembersIncrement() AS VOID
        // GWMAIN AUTO/MAIN: blank automatic input preserves a stored
        // line and a trailing comma reuses the previous increment.
        VAR script := e"10 PRINT \"KEEP\"\nAUTO 10,5\n\nPRINT \"NEW\"\n"+((CHAR)3):ToString()+e"\nLIST\nAUTO .,\n\nPRINT \"THIRD\"\n"+((CHAR)3):ToString()+e"\nRUN\nSYSTEM\n"
        USING VAR input := StringReader{script}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{input,output}}
        runner:Run(NULL,CancellationToken.None)
        VAR nl := Environment.NewLine
        VAR expected := <STRING>{BasicProductInfo.StartupBanner,"Ok","10*","15 ","20 ","Ok",e"10 PRINT \"KEEP\"",e"15 PRINT \"NEW\"","Ok","15*","20 ","25 ","Ok","KEEP","NEW","THIRD","Ok"}
        Assert.Equal(String.Join(nl,expected)+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD AutoDefaultsAndLineNumberLimits() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"AUTO ,20")
        Submit(session,"PRINT 1")
        Submit(session,"")
        USING VAR cancellation := CancellationTokenSource{}
        cancellation:Cancel()
        Assert.False(session:SubmitLine("PRINT 9",cancellation:Token))
        Submit(session,"LIST")
        Assert.Equal("10 PRINT 1"+Environment.NewLine,output:ToString())
        Submit(session,"AUTO 65529,1")
        Submit(session,"PRINT 9")
        Submit(session,"LIST 65529")
        Assert.EndsWith("65529 PRINT 9"+Environment.NewLine,output:ToString())
        Submit(session,"AUTO 65529")
        Assert.False(session:SubmitLine("",CancellationToken.None))
        Assert.False(session:SubmitLine("AUTO 10,0",CancellationToken.None))
        Assert.False(session:SubmitLine("AUTO 65530",CancellationToken.None))
        Submit(session,"LIST 65529")
        VAR nl := Environment.NewLine
        Assert.EndsWith("Undefined line number"+nl+"Illegal function call"+nl+"Syntax error"+nl+"65529 PRINT 9"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NativeAutoAllowsEditingTheGeneratedNumber() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}}
        PostLine(keyboard,"AUTO 10,5")
        // Move left from the generated "10 " prefix, replace its last
        // digit, then return to the body. The next number follows 12.
        keyboard:Post(BasicKeyStroke{0,0x4B,0,0x4B})
        keyboard:Post(BasicKeyStroke{0,0x4B,0,0x4B})
        keyboard:PostCharacter(50)
        keyboard:Post(BasicKeyStroke{0,0x4D,0,0x4D})
        PostLine(keyboard,e"PRINT \"EDITED\"")
        keyboard:PostCharacter(3)
        PostLine(keyboard,"LIST")
        PostLine(keyboard,"RUN")
        PostLine(keyboard,"SYSTEM")
        keyboard:Complete()
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains("17 ",output:ToString())
        Assert.Contains(e"12 PRINT \"EDITED\"",output:ToString())
        Assert.Contains("EDITED"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NativeBreakDiscardsTheUnsubmittedAutoEntry() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        USING VAR output := StringWriter{}
        VAR publisher := BasicDisplayPublisher{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,output,publisher}}
        PostLine(keyboard,"AUTO 10,5")
        PostLine(keyboard,e"PRINT \"SAVED\"")
        PostText(keyboard,e"PRINT \"DISCARD\"")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicTextSnapshot
                RETURN frame != NULL .AND. frame:CursorVisible .AND. BasicText.Decode(frame:Characters:ToArray()):Contains(e"15 PRINT \"DISCARD\"")
            },TimeSpan.FromSeconds(5)))
            VAR before := (BasicTextSnapshot)publisher:Latest
            runner:RequestBreak()
            Assert.True(SpinWait.SpinUntil({ =>
                VAR frame := publisher:Latest ASTYPE BasicTextSnapshot
                RETURN frame != NULL .AND. frame:CursorVisible .AND. frame:CursorRow > before:CursorRow .AND. frame:CursorColumn == 0
            },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"LIST")
            PostLine(keyboard,"RUN")
            PostLine(keyboard,"SYSTEM")
            worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
            Assert.Contains(e"10 PRINT \"SAVED\"",output:ToString())
            Assert.Contains("SAVED"+Environment.NewLine,output:ToString())
            Assert.DoesNotContain("15 PRINT",output:ToString())
            Assert.DoesNotContain("DISCARD"+Environment.NewLine,output:ToString())
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
        END TRY
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD PostText(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        FOREACH character AS BYTE IN BasicText.Encode(text)
            Assert.True(keyboard:PostCharacter(character))
        NEXT
    END METHOD

    PRIVATE STATIC METHOD PostLine(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        PostText(keyboard,text)
        Assert.True(keyboard:PostCharacter(13))
    END METHOD
END CLASS
