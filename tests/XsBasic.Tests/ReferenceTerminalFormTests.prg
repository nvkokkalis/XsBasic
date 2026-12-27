USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS RedirectedTestReader INHERIT TextReader
    PRIVATE INITONLY _release := TaskCompletionSource<INT>{TaskCreationOptions.RunContinuationsAsynchronously} AS TaskCompletionSource<INT>
    PRIVATE _reads AS INT

    PUBLIC OVERRIDE METHOD Read() AS INT
        IF Interlocked.Increment(REF _reads) == 1
            RETURN _release:Task:GetAwaiter():GetResult()
        ENDIF
        RETURN -1
    END METHOD

    INTERNAL METHOD CompleteRead() AS VOID
        _release:TrySetResult(81)
    END METHOD
END CLASS

INTERNAL SEALED CLASS TestConsoleEdit
    INTERNAL PROPERTY InitialText AS STRING AUTO GET
    INTERNAL PROPERTY EditedText AS STRING AUTO GET
    INTERNAL PROPERTY Cursor AS INT AUTO GET
    INTERNAL PROPERTY Cancelled AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(editedText AS STRING, initialText := "" AS STRING, cursor := -1 AS INT, cancelled := FALSE AS LOGIC)
        SELF:EditedText := editedText
        SELF:InitialText := initialText
        SELF:Cursor := IIF(cursor < 0,editedText:Length,cursor)
        SELF:Cancelled := cancelled
    END CONSTRUCTOR
END CLASS

INTERNAL CLASS TestEditableConsole IMPLEMENTS IBasicKeySource, IBasicConsoleLineSource, IBasicEditableConsoleLineSource
    PRIVATE INITONLY _edits AS Queue<TestConsoleEdit>

    INTERNAL CONSTRUCTOR(edits AS TestConsoleEdit[])
        _edits := Queue<TestConsoleEdit>{edits}
    END CONSTRUCTOR

    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        RETURN NULL
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        RETURN NULL
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        NOP
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
    END METHOD

    PUBLIC METHOD ReadBody(maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC) AS STRING
        THROW InvalidOperationException{"Expected the editable console protocol."}
    END METHOD

    PUBLIC METHOD ReadEditedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?) AS STRING
        VAR edit := _edits:Dequeue()
        Assert.Equal(edit:InitialText,initialText)
        Assert.InRange(cursorOffset,0,initialText:Length)
        Assert.True(edit:EditedText:Length <= maximumLength)
        update?:Invoke(initialText,cursorOffset)
        update?:Invoke(edit:EditedText,IIF(keepCursorOnEnter,edit:Cursor,edit:EditedText:Length))
        IF edit:Cancelled
            THROW OperationCanceledException{cancellation}
        ENDIF
        RETURN edit:EditedText
    END METHOD
END CLASS

INTERNAL SEALED CLASS TestBoundedConsole INHERIT TestEditableConsole IMPLEMENTS IBasicBoundedConsoleLineSource
    INTERNAL CONSTRUCTOR(edits AS TestConsoleEdit[])
        SUPER(edits)
    END CONSTRUCTOR

    PUBLIC METHOD ReadBoundedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?, fits AS Func<STRING,LOGIC>) AS STRING
        Assert.False(fits:Invoke(String{(CHAR)10,25}))
        Assert.True(fits:Invoke(e"AB\nCD"))
        RETURN SUPER:ReadEditedBody(initialText,cursorOffset,maximumLength,cancellation,readKey,suppressEnter,keepCursorOnEnter,update)
    END METHOD
END CLASS

PUBLIC CLASS ReferenceTerminalFormTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD PhysicalEditorReflectsLogicalLfAndUsesTheBasicScreenRowBudget() AS VOID
        VAR keyboard := TestBoundedConsole{<TestConsoleEdit>{TestConsoleEdit{e"AB\nCD","",3}}}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,keyboard,FALSE,NULL,FALSE,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"KEY OFF:CLS:LOCATE 1,1:LINE INPUT ;\"X\";A$")
        Submit(session,e"IF A$<>\"AB\"+CHR$(10)+\"CD\" THEN ERROR 5")
        Assert.Equal(2,terminal:CursorRow)
        Assert.Equal(1,terminal:CursorColumn)
        Assert.Equal(88,terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(66,terminal:ScreenValue(1,3,FALSE))
        Assert.Equal(67,terminal:ScreenValue(2,1,FALSE))
        Assert.Equal("X",output:ToString())
    END METHOD

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD PhysicalEditorReflectsPromptBodyAndCursorWithoutDoubleOutput(redirected AS LOGIC) AS VOID
        VAR keyboard := TestEditableConsole{<TestConsoleEdit>{TestConsoleEdit{"HELLO","",2}}}
        USING VAR output := StringWriter{}
        USING VAR screen := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,keyboard,FALSE,IIF(redirected,screen,NULL),redirected,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"KEY OFF:CLS:LOCATE 1,1:LINE INPUT ;\"X\";A$")
        Submit(session,e"IF A$<>\"HELLO\" THEN ERROR 5")
        Assert.Equal(IIF(redirected,3,4),terminal:CursorColumn)
        Assert.Equal(1,terminal:CursorRow)
        Assert.Equal(IIF(redirected,72,88),terminal:ScreenValue(1,1,FALSE))
        Assert.Equal(69,terminal:ScreenValue(1,IIF(redirected,2,3),FALSE))
        Assert.Equal("X",output:ToString())
        Assert.Equal("",screen:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD PhysicalEditorPrefillsEditAndSyntaxErrorLinesAndDiscardsCancelledChanges() AS VOID
        VAR keyboard := TestEditableConsole{<TestConsoleEdit>{;
            TestConsoleEdit{e"10 PRINT \"OLD\""},TestConsoleEdit{"EDIT 10"},;
            TestConsoleEdit{e"10 PRINT \"IGNORED\"",e"10 PRINT \"OLD\"",-1,TRUE},;
            TestConsoleEdit{"EDIT 10"},TestConsoleEdit{e"10 PRINT \"NEW\"",e"10 PRINT \"OLD\""},;
            TestConsoleEdit{"20 PRINT )"},TestConsoleEdit{"RUN"},;
            TestConsoleEdit{e"20 PRINT \"FIXED\"", "20 PRINT )"},;
            TestConsoleEdit{"LIST"},TestConsoleEdit{"SYSTEM"}}}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output,keyboard}
        USING VAR runner := BasicInteractiveRunner{terminal}
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains("Syntax error in 20",output:ToString())
        Assert.Contains(e"10 PRINT \"NEW\"",output:ToString())
        Assert.Contains(e"20 PRINT \"FIXED\"",output:ToString())
        Assert.DoesNotContain("IGNORED",output:ToString())
    END METHOD

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD RedirectedEofPreservesLookaheadAcrossInputForms(dosTerminator AS LOGIC) AS VOID
        // 1989 User's Guide, section 2.3: redirected input terminates
        // at Ctrl+Z and can be tested using EOF. Actual pipes also end.
        VAR script := e"AB12\r\nZ"+IIF(dosTerminator,((CHAR)26):ToString()+"IGNORED","")
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{StringReader{script},output}
        Submit(session,e"IF EOF(0)<>0 OR EOF(0)<>0 THEN ERROR 5")
        Submit(session,e"IF INKEY$<>\"A\" THEN ERROR 5")
        Submit(session,e"IF EOF(0)<>0 OR INPUT$(1)<>\"B\" THEN ERROR 5")
        Submit(session,e"LINE INPUT B$:IF B$<>\"12\" THEN ERROR 5")
        Submit(session,e"IF EOF(0)<>0 OR INKEY$<>\"Z\" THEN ERROR 5")
        Submit(session,e"IF EOF(0)<>-1 OR EOF(0)<>-1 OR INKEY$<>\"\" THEN ERROR 5")
        Assert.False(session:SubmitLine("A$=INPUT$(1)",CancellationToken.None))
        Assert.Contains("Input past end",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ExplicitKeyboardAndScreenRemainSeparateFromRedirectedStreams() AS VOID
        USING VAR physicalKeyboard := BasicKeyboardQueue{}
        USING VAR redirectedOutput := StringWriter{}
        USING VAR attachedScreen := StringWriter{}
        VAR terminal := BasicTextTerminal{StringReader{"AB"},redirectedOutput,BasicVideoProfile.Ega,physicalKeyboard,TRUE,attachedScreen}
        USING VAR session := BasicSession{terminal}
        physicalKeyboard:PostCharacter(88)
        physicalKeyboard:PostCharacter(89)
        Submit(session,e"OPEN \"KYBD:\" FOR INPUT AS 1:OPEN \"SCRN:\" FOR OUTPUT AS 2")
        Submit(session,e"IF EOF(0)<>0 OR EOF(1)<>0 THEN ERROR 5")
        // EOF(1) echoes and backs up the physical X key, independently
        // of the redirected A byte buffered by EOF(0).
        Submit(session,e"IF INPUT$(2,#1)<>\"XY\" OR INPUT$(2)<>\"AB\" OR EOF(0)<>-1 THEN ERROR 5")
        Submit(session,e"PRINT \"STD\";:PRINT #2,\"SCRN\";:CLOSE")
        Assert.Equal("STD",redirectedOutput:ToString())
        Assert.Equal("XSCRN",attachedScreen:ToString())
        Assert.False(session:SubmitLine("ERROR 5",CancellationToken.None))
        Assert.Contains("Illegal function call",redirectedOutput:ToString())
        Assert.Contains("Illegal function call",attachedScreen:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD HostRedirectionUsesIndependentColumnsAndScreenMemory() AS VOID
        // Microsoft User's Guide section 2.3 and GIO86 UPDPOS.
        USING VAR output := StringWriter{}
        USING VAR screen := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,NULL,TRUE,screen,TRUE,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"KEY OFF:WIDTH 40:CLS:PRINT STRING$(50,65);:PRINT TAB(60);\"B\";")
        Submit(session,"IF SCREEN(1,1)<>32 OR POS(0)<>1 OR CSRLIN<>1 THEN ERROR 5")
        Submit(session,e"OPEN \"SCRN:\" FOR OUTPUT AS #1:PRINT #1,\"X\";:CLOSE #1")
        Submit(session,"IF SCREEN(1,1)<>88 OR POS(0)<>2 THEN ERROR 5")
        Assert.Equal(String{'A',50}+String{' ',9}+"B",output:ToString())
        Assert.Equal("X",screen:ToString())
        Assert.False(session:SubmitLine("ERROR 5",CancellationToken.None))
        Assert.EndsWith(e"\r\nIllegal function call\r\n",output:ToString())
        Assert.Equal("X"+Environment.NewLine+"Illegal function call"+Environment.NewLine,screen:ToString())
    END METHOD

    [Theory];
    [InlineData(7,2,1)];
    [InlineData(10,3,1)];
    [InlineData(28,2,2)];
    [InlineData(13,2,1)];
    PUBLIC METHOD NamedScreenWidthWrapsBeforeEmbeddedControls(character AS INT, row AS INT, column AS INT) AS VOID
        // GIOSCN SCNOL1/SCNOL2 applies the file width to the next byte,
        // including controls, except CR and an already filtered LF.
        USING VAR output := StringWriter{}
        USING VAR screen := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,NULL,TRUE,screen,TRUE,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"KEY OFF:CLS:OPEN \"SCRN:\" FOR OUTPUT AS 1:WIDTH #1,3")
        Submit(session,e"PRINT #1,\"ABC\"+CHR$("+character:ToString()+");")
        Submit(session,"IF CSRLIN<>"+row:ToString()+" OR POS(0)<>"+column:ToString()+" OR SCREEN(1,3)<>67 THEN ERROR 5")
        VAR expected := "ABC"+IIF(character == 13,"",e"\r\n")+((CHAR)character):ToString()
        Assert.Equal(expected,screen:ToString())
        Assert.Empty(output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NamedScreenWidthKeepsCrLfAndPhysicalWrapRules() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"KEY OFF:WIDTH 40:CLS:OPEN \"SCRN:\" FOR OUTPUT AS 1:WIDTH #1,3")
        Submit(session,e"PRINT #1,\"ABC\"+CHR$(13)+CHR$(10)+\"D\";")
        Submit(session,"IF CSRLIN<>2 OR POS(0)<>2 OR SCREEN(2,1)<>68 THEN ERROR 5")
        Assert.Equal(e"ABC\r\nD",output:ToString())
        Submit(session,e"CLS:WIDTH #1,40:PRINT #1,STRING$(41,65);")
        Submit(session,"IF CSRLIN<>2 OR POS(0)<>2 OR SCREEN(1,40)<>65 OR SCREEN(2,1)<>65 THEN ERROR 5")
    END METHOD

    [Theory];
    [InlineData("A$=INPUT$(1)",TRUE)];
    [InlineData("A$=INPUT$(1)",FALSE)];
    [InlineData("LINE INPUT A$",TRUE)];
    [InlineData("INPUT A$",FALSE)];
    [InlineData("RANDOMIZE",TRUE)];
    [InlineData("X%=EOF(0)",FALSE)];
    [InlineData("A$=INKEY$",FALSE)];
    PUBLIC METHOD HostInputExhaustionBypassesBasicErrorHandler(statement AS STRING, dosTerminator AS LOGIC) AS VOID
        USING VAR output := StringWriter{}
        VAR input := StringReader{IIF(dosTerminator,((CHAR)26):ToString(),"")}
        VAR terminal := BasicTextTerminal{input,output,BasicVideoProfile.Ega,NULL,TRUE,NULL,TRUE,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,"10 ON ERROR GOTO 100")
        Submit(session,"20 "+statement)
        Submit(session,e"30 PRINT \"AFTER\":SYSTEM")
        Submit(session,e"100 PRINT \"TRAPPED\":RESUME NEXT")
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.True(session:ExitRequested)
        Assert.DoesNotContain("AFTER",output:ToString())
        Assert.DoesNotContain("TRAPPED",output:ToString())
        Assert.DoesNotContain("Input past end",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DosEndMarkerRemainsProbeableAndNumberedFileEofIsTrappable() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{StringReader{e"A\x1AIGNORED"},output,BasicVideoProfile.Ega,NULL,TRUE,NULL,TRUE,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"IF EOF(0)<>0 OR INPUT$(1)<>\"A\" OR EOF(0)<>-1 OR EOF(0)<>-1 OR INKEY$<>\"\" THEN ERROR 5")
        Submit(session,"10 ON ERROR GOTO 100")
        Submit(session,e"20 OPEN \"NUL\" FOR INPUT AS #1:A$=INPUT$(1,#1)")
        Submit(session,"30 SYSTEM")
        Submit(session,"100 WRITE ERR:RESUME NEXT")
        Submit(session,"RUN")
        Assert.Equal(e"62\r\n",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RedirectedBreakClosesOpenFilesImmediately() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR output := StringWriter{}
            VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,NULL,TRUE,NULL,TRUE,TRUE}
            USING VAR session := BasicSession{terminal}
            Submit(session,e"OPEN \""+filename+e"\" FOR OUTPUT AS #1:PRINT #1,\"PENDING\";")
            USING VAR cancellation := CancellationTokenSource{}
            cancellation:Cancel()
            Assert.False(session:SubmitLine("CONT",cancellation:Token))
            Assert.True(session:ExitRequested)
            Assert.Contains("Break",output:ToString())
            Assert.Equal(BasicText.Encode("PENDING"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InteractiveEofZeroAndPhysicalControlZRemainKeyboardInput() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal}
        Submit(session,"IF EOF(0)<>0 THEN ERROR 5")
        keyboard:PostCharacter(26)
        Submit(session,"IF INPUT$(1)<>CHR$(26) OR EOF(0)<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD GuestBiosKeyboardBytesReachNamedKeyboardDuringRedirection() AS VOID
        USING VAR physicalKeyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{StringReader{"Z"},TextWriter.Null,BasicVideoProfile.Ega,physicalKeyboard,TRUE}
        USING VAR session := BasicSession{terminal}
        Submit(session,"DEF SEG=0:P%=PEEK(&H41C):POKE &H400+P%,81:POKE &H401+P%,16:POKE &H41C,30+(P%-28) MOD 32")
        Submit(session,e"OPEN \"KYBD:\" FOR INPUT AS #1:IF INPUT$(1,#1)<>\"Q\" OR INKEY$<>\"Z\" THEN ERROR 5")
        Submit(session,"CLOSE #1:DEF SEG")
    END METHOD

    [Fact];
    PUBLIC METHOD DefaultAndLegacyKeyboardOpenModesAreNormalizedToInput() AS VOID
        // GIOKYB KYBOPN forces the default random mode to sequential input.
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal}
        keyboard:PostCharacter(75)
        keyboard:PostCharacter(89)
        Submit(session,e"OPEN \"KYBD:\" AS #1:IF PEEK(VARPTR(#1))<>1 OR INPUT$(1,#1)<>\"K\" THEN ERROR 5")
        Submit(session,e"OPEN \"R\",#2,\"KYBD:\":IF PEEK(VARPTR(#2))<>1 OR INPUT$(1,#2)<>\"Y\" THEN ERROR 5")
        Assert.False(session:SubmitLine(e"OPEN \"KYBD:\" FOR OUTPUT AS #3",CancellationToken.None))
        Submit(session,"IF ERR<>54 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"OPEN \"KYBD:\" ACCESS WRITE AS #3",CancellationToken.None))
        Submit(session,"IF ERR<>54 THEN ERROR 5:CLOSE")
    END METHOD

    [Fact];
    PUBLIC METHOD CancelledRedirectProbeRetainsThePendingRead() AS VOID
        USING VAR reader := RedirectedTestReader{}
        VAR runtime := BasicRuntime{BasicVariables{},BasicTextTerminal{reader,TextWriter.Null}}
        USING VAR cancellation := CancellationTokenSource{50}
        TRY
            VAR parser := BasicParser{BasicLexer.Tokenize("EOF(0)"),runtime,0,cancellation:Token}
            Assert.ThrowsAny<OperationCanceledException>({ => parser:Expression(1) })
        FINALLY
            reader:CompleteRead()
        END TRY
        VAR nextRead := BasicParser{BasicLexer.Tokenize("INPUT$(1)"),runtime,0}
        Assert.Equal("Q",nextRead:Expression(1):StringValue())
        VAR finalProbe := BasicParser{BasicLexer.Tokenize("EOF(0)"),runtime,0}
        Assert.Equal(-1.0,finalProbe:Expression(1):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD IntegerCursorQueriesAndOptionalTextControls() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR runtime := BasicRuntime{BasicVariables{},terminal}
        FOREACH source AS STRING IN <STRING>{"POS(0)",e"POS(\"ignored\")","CSRLIN","LPOS(0)","SCREEN(1,1)","SCREEN(1,1,1)"}
            VAR parser := BasicParser{BasicLexer.Tokenize(source),runtime,0}
            Assert.Equal('%',parser:Expression(1):Kind)
        NEXT
        USING VAR session := BasicSession{terminal}
        Submit(session,"WIDTH (40):LOCATE ,5,,1,6:LOCATE")
        Assert.Equal(40,terminal:Width)
        Assert.Equal(5,terminal:CursorColumn)
        Submit(session,"VIEW PRINT 3 TO 5:CLS 2,:VIEW PRINT")
        Assert.Equal(1,terminal:TopRow)
        Submit(session,"WIDTH 80,25,:CLS 0")
        Assert.Equal(80,terminal:Width)
    END METHOD

    [Fact];
    PUBLIC METHOD InputPromptSeparatorAndLeadingSemicolonForms() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{StringReader{e"1\n2\n3\n4\nA,B\nC,D\nE,F\n"},output}
        Submit(session,e"INPUT A%:INPUT ;B%:INPUT \"C\";C%:INPUT \"D\",D%")
        Submit(session,e"LINE INPUT ;A$:LINE INPUT \"B\";B$:LINE INPUT ;\"C\",C$")
        Submit(session,e"IF A%<>1 OR B%<>2 OR C%<>3 OR D%<>4 OR A$<>\"A,B\" OR B$<>\"C,D\" OR C$<>\"E,F\" THEN ERROR 5")
        Assert.Contains("C? ",output:ToString())
        Assert.Contains("D",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD PrintShorthandAndEmptyOutputListsUseTheSameFormatter() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Submit(session,e"? \"A\";:PRINT \"B\":?:WRITE")
        Assert.Equal("AB"+Environment.NewLine+Environment.NewLine+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
