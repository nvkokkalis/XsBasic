USING System
USING System.Collections.Generic
USING System.IO
USING System.Text
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SourceEditorSessionTests
    [Fact];
    PUBLIC METHOD UnchangedApplyPreservesTheStoppedContinuationAndChangedApplyReplacesTheProgram() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Submit(session,"10 A=7:STOP")
        Submit(session,"20 PRINT A:END")
        Submit(session,"RUN")
        VAR document := session:CaptureSourceDocument()
        Assert.False(session:ApplySourceDraft(document:Parse(document:Text)))
        Submit(session,"CONT")
        Assert.EndsWith(" 7 "+Environment.NewLine,output:ToString())
        Assert.True(session:ApplySourceDraft(document:Parse(e"10 PRINT \"NEW\"\r\n20 END")))
        output:GetStringBuilder():Clear()
        Submit(session,"PRINT A")
        Submit(session,"RUN")
        Assert.Equal(" 0 "+Environment.NewLine+"NEW"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidReplacementPreservesVariablesAndOpenFilesBeforeAValidApply() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-source-"):FullName
        TRY
            USING VAR output := StringWriter{}
            VAR driveMap := Dictionary<CHAR,STRING>{}
            driveMap:Add('A',folder)
            VAR options := BasicSessionOptions{mounts := driveMap,defaultDrive := 'A',maximumMemory := 10000}
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            Submit(session,"10 END")
            Submit(session,"A=42")
            Submit(session,e"OPEN \"A:LIVE.DAT\" FOR OUTPUT AS #1:PRINT #1,\"ONE\"")
            VAR document := session:CaptureSourceDocument()
            Assert.False(session:ApplySourceDraft(document:Parse(document:Text)))
            VAR oversized := StringBuilder{}
            FOR VAR index := 1 UPTO 80
                oversized:Append(index*10):Append(" REM "):Append(String{'X',100}):Append(e"\r\n")
            NEXT
            Assert.Equal(7,Assert.Throws<BasicRuntimeException>({ => session:ApplySourceDraft(document:Parse(oversized:ToString())) }):Code)
            VAR wrongPage := BasicSourceDocument{BasicProgram{BasicCodePage.Get(737)}}:Parse("10 END")
            Assert.Throws<ArgumentException>({ => session:ApplySourceDraft(wrongPage) })
            Assert.Equal(document:Text,session:CaptureSourceDocument():Text)
            Submit(session,"PRINT A")
            Submit(session,e"PRINT #1,\"TWO\"")
            Assert.EndsWith(" 42 "+Environment.NewLine,output:ToString())
            Assert.True(session:ApplySourceDraft(document:Parse("")))
            Assert.Empty(session:CaptureSourceDocument():Text)
            Assert.Equal(<BYTE>{79,78,69,13,10,84,87,79,13,10,26},File.ReadAllBytes(Path.Combine(folder,"LIVE.DAT")))
        FINALLY
            Directory.Delete(folder,TRUE)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD SourceCaptureProjectsGuestProgramWritesAndRespectsProtection() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Submit(session,e"10 PRINT \"A\"")
        Submit(session,"POKE "+(BasicSessionOptions.DefaultOrigin+8):ToString()+",66")
        Assert.Equal(e"10 PRINT \"B\"\r\n",session:CaptureSourceDocument():Text)
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 END")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => session:CaptureSourceDocument() }):Code)
            VAR draft := BasicSourceDocument{program}:Parse("10 PRINT 1")
            Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => session:ApplySourceDraft(draft) }):Code)
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD PromptHandoffRetriesAnInvalidApplyRunsTheDraftAndIsolatesProgramInputAndAuto() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        VAR printers := BasicPrinters{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher}
        USING VAR runner := BasicInteractiveRunner{terminal,printers,FALSE,BasicSessionOptions{maximumMemory := 10000}}
        PostLine(keyboard,e"10 PRINT \"ORIGINAL\"")
        PostLine(keyboard,"PRINT 123+321")
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(WaitForText(publisher," 444 ",runner,TRUE))
            VAR editor := runner:TryOpenSourceEditor()
            Assert.NotNull(editor)
            VAR document := editor:Snapshot:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
            Assert.Equal(e"10 PRINT \"ORIGINAL\"\r\n",document:Text)
            Assert.False(runner:CanEditSource)
            Assert.Null(runner:TryOpenSourceEditor())
            VAR oversized := StringBuilder{}
            FOR VAR index := 1 UPTO 80
                oversized:Append(index*10):Append(" REM "):Append(String{'X',100}):Append(e"\r\n")
            NEXT
            Assert.Equal(7,Assert.Throws<BasicRuntimeException>({ => editor:ApplyAsync(document:Parse(oversized:ToString())):WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult() }):Code)
            VAR draft := document:Parse(e"10 INPUT \"ENTER VALUE\";A$\r\n20 LPRINT A$:END")
            Assert.True(editor:ApplyAsync(draft):WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult())
            // Stale terminal keys cannot reach the program run by the editor.
            PostLine(keyboard,"SYSTEM")
            editor:Close(TRUE)
            Assert.True(WaitForText(publisher,"ENTER VALUE",runner,FALSE))
            Assert.Null(runner:TryOpenSourceEditor())
            PostLine(keyboard,"ANSWER")
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            VAR second := runner:TryOpenSourceEditor()
            Assert.NotNull(second)
            Assert.Contains(e"20 LPRINT A$:END",second:Snapshot:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult():Text)
            second:Close()
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"AUTO 100")
            Assert.True(WaitForText(publisher,"100 ",runner,FALSE))
            Assert.Null(runner:TryOpenSourceEditor())
            runner:RequestBreak()
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"SYSTEM")
            WaitForWorker(worker)
            Assert.Equal(BasicText.Encode(e"ANSWER\r\n"),printers:GetPort(1):GetBytes())
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ShutdownReleasesAnOpenEditorAndRejectsLateApplyRequests() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        USING VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}}
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            VAR editor := runner:TryOpenSourceEditor()
            Assert.NotNull(editor)
            VAR document := editor:Snapshot:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
            shutdown:Cancel()
            WaitForWorker(worker)
            Assert.Throws<InvalidOperationException>({ => editor:ApplyAsync(document:Parse("10 END")):GetAwaiter():GetResult() })
            editor:Close()
            Assert.False(runner:CanEditSource)
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CancelReturnsToTheUnsubmittedTerminalCommand() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR shutdown := CancellationTokenSource{}
        VAR publisher := BasicDisplayPublisher{}
        USING VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,TextWriter.Null,publisher}}
        VAR worker := Task.Run({ => runner:Run(NULL,shutdown:Token) })
        TRY
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            FOREACH character AS BYTE IN BasicText.Encode("PRINT 2+")
                Assert.True(keyboard:PostCharacter(character))
            NEXT
            Assert.True(WaitForText(publisher,"PRINT 2+",runner,TRUE))
            VAR editor := runner:TryOpenSourceEditor()
            Assert.NotNull(editor)
            Assert.Empty(editor:Snapshot:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult():Text)
            editor:Close()
            Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
            PostLine(keyboard,"3")
            Assert.True(WaitForText(publisher," 5 ",runner,TRUE))
            PostLine(keyboard,"SYSTEM")
            WaitForWorker(worker)
        FINALLY
            shutdown:Cancel()
            keyboard:Complete()
            WaitForWorker(worker)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedOpeningFailureReturnsToAnOrdinaryPrompt() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 END")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            USING VAR keyboard := BasicKeyboardQueue{}
            USING VAR shutdown := CancellationTokenSource{}
            USING VAR runner := BasicInteractiveRunner{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}}
            VAR worker := Task.Run({ => runner:Run(filename,shutdown:Token) })
            TRY
                Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
                VAR editor := runner:TryOpenSourceEditor()
                Assert.NotNull(editor)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => editor:Snapshot:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult() }):Code)
                Assert.True(SpinWait.SpinUntil({ => runner:CanEditSource },TimeSpan.FromSeconds(5)))
                editor:Close()
                PostLine(keyboard,"SYSTEM")
                WaitForWorker(worker)
            FINALLY
                shutdown:Cancel()
                keyboard:Complete()
                WaitForWorker(worker)
            END TRY
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD PostLine(keyboard AS BasicKeyboardQueue, text AS STRING) AS VOID
        FOREACH character AS BYTE IN BasicText.Encode(text)
            Assert.True(keyboard:PostCharacter(character))
        NEXT
        Assert.True(keyboard:PostCharacter(13))
    END METHOD

    PRIVATE STATIC METHOD WaitForText(publisher AS BasicDisplayPublisher, text AS STRING, runner AS BasicInteractiveRunner, available AS LOGIC) AS LOGIC
        RETURN SpinWait.SpinUntil({ =>
            VAR frame := publisher:Latest ASTYPE BasicTextSnapshot
            RETURN frame != NULL .AND. frame:CursorVisible .AND. BasicText.Decode(frame:Characters:ToArray()):Contains(text) .AND. runner:CanEditSource == available
        },TimeSpan.FromSeconds(5))
    END METHOD

    PRIVATE STATIC METHOD WaitForWorker(worker AS Task) AS VOID
        worker:WaitAsync(TimeSpan.FromSeconds(5)):GetAwaiter():GetResult()
    END METHOD
END CLASS
