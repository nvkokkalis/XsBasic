USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ProgramEditingTests
    [Theory];
    [InlineData(0)];
    [InlineData(1)];
    [InlineData(7)];
    [InlineData(130)];
    [InlineData(255)];
    PUBLIC METHOD NumberedEditsDetermineEmptinessAfterCrunching(value AS INT) AS VOID
        // GWMAIN EDENT/CHRGTR tests the tokenized line for emptiness.
        VAR program := BasicProgram{}
        Assert.True(program:TryEdit("10 PRINT 7"))
        VAR source := "10 "+BasicText.Decode(<BYTE>{(BYTE)value})
        Assert.True(program:TryEdit(source))
        Assert.Null(program:GetLine(10))
        Assert.Equal(8,Assert.Throws<BasicRuntimeException>({ => program:TryEdit(source) }):Code)
        Assert.Equal(10,program:LastLineNumber)
    END METHOD

    [Fact];
    PUBLIC METHOD NormalizedNumberedEditsRetainColonCommentsAndLiteralBytes() AS VOID
        VAR program := BasicProgram{}
        VAR character := BasicText.Decode(<BYTE>{130})
        Assert.True(program:TryEdit("10 :"+character))
        Assert.True(program:TryEdit("20 REM "+character))
        Assert.True(program:TryEdit("30 DATA "+character))
        Assert.True(program:TryEdit(e"40 PRINT \""+character+e"\""))
        Assert.Equal(":",program:GetLine(10):Source)
        Assert.Equal("REM "+character,program:GetLine(20):Source)
        Assert.Equal("DATA "+character,program:GetLine(30):Source)
        Assert.Equal(e"PRINT \""+character+e"\"",program:GetLine(40):Source)
    END METHOD

    [Fact];
    PUBLIC METHOD ListingAndRenumberingUseBothDotBoundsAndRetainEventTargets() AS VOID
        USING VAR output := StringWriter{}
        VAR printers := BasicPrinters{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},printers}
        Submit(session,"10 ON KEY(1) GOSUB 40:ON TIMER(1) GOSUB 40")
        Submit(session,"20 END")
        Submit(session,"30 REM DELETE ME")
        Submit(session,"40 RETURN")
        Submit(session,"DELETE 30")
        Submit(session,"LIST 20")
        Submit(session,"LIST .-40")
        Submit(session,"LIST 10-.")
        Submit(session,"LIST 20")
        Submit(session,"RENUM 100,.")
        output:GetStringBuilder():Clear()
        Submit(session,"LIST")
        VAR expected := "10 ON KEY(1) GOSUB 110:ON TIMER(1) GOSUB 110"+Environment.NewLine+"100 END"+Environment.NewLine+"110 RETURN"+Environment.NewLine
        Assert.Equal(expected,output:ToString())
        Submit(session,"LLIST")
        Submit(session,"LLIST 100-110")
        Assert.Equal(BasicText.Encode(expected:Replace(Environment.NewLine,e"\r\n")+e"100 END\r\n110 RETURN\r\n"),printers:GetPort(1):GetBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD RenumRewritesOnlyStoredLineReferences() AS VOID
        // GWMAIN LINRES and SCCLIN: reference tokens are distinct from
        // ordinary numeric literals, including the unusual AUTO/RENUM args.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"0 REM ZERO")
        Submit(session,"10 ON ERROR GOTO 0:ON X GOTO 20,30,999")
        Submit(session,"20 IF X=1 THEN 0 ELSE GOSUB 30")
        Submit(session,e"30 DATA 20,\"GOTO 10\":REM 10")
        Submit(session,e"40 CHAIN \"NEXT\",20:PRINT 20")
        Submit(session,"50 AUTO 10,20:RENUM 10,20,30")
        Submit(session,"60 IF ERL=30 THEN RESUME 40:LIST 10-20")
        Submit(session,"RENUM 100,,10:PRINT 999")
        Assert.Equal("Undefined line 999 in 10"+Environment.NewLine,output:ToString())
        output:GetStringBuilder():Clear()
        Submit(session,"LIST")
        VAR expected := <STRING>{"100  REM ZERO","110 ON ERROR GOTO 0:ON X GOTO 120,130,999","120 IF X=1 THEN 100 ELSE GOSUB 130",e"130 DATA 20,\"GOTO 10\":REM 10",e"140 CHAIN \"NEXT\",20:PRINT 20","150 AUTO 110,120:RENUM 110,120,130","160 IF ERL=130 THEN RESUME 140:LIST 110-120"}
        Assert.Equal(String.Join(Environment.NewLine,expected)+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD PartialRenumRejectsCollisionOverflowAndInvalidIncrementAtomically() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 GOTO 30")
        Submit(session,"20 PRINT 2")
        Submit(session,"30 PRINT 3")
        Submit(session,"40 END")
        Submit(session,"RENUM 100,30,5")
        Assert.False(session:SubmitLine("RENUM 15,100,10",CancellationToken.None))
        Assert.False(session:SubmitLine("RENUM 65529,100,1",CancellationToken.None))
        Assert.False(session:SubmitLine("RENUM ,,0",CancellationToken.None))
        Assert.False(session:SubmitLine("RENUM 100,,",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat(Enumerable.Repeat("Illegal function call"+nl,4)),output:ToString())
        output:GetStringBuilder():Clear()
        Submit(session,"LIST")
        Assert.Equal("10 GOTO 100"+nl+"20 PRINT 2"+nl+"100 PRINT 3"+nl+"105 END"+nl,output:ToString())
        Submit(session,"RUN")
        Assert.EndsWith(" 3 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RenumRelocatesSuspendedSubroutineWithoutClearingVariables() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 A=7:GOSUB 30:PRINT A:END")
        Submit(session,"30 STOP:RETURN")
        Submit(session,"RUN")
        Submit(session,"RENUM 100")
        Submit(session,"CONT")
        Assert.Equal("Break in 30"+Environment.NewLine+" 7 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DeleteSupportsRangesDotAndEmptyRangeErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 PRINT 1")
        Submit(session,"20 PRINT 2")
        Submit(session,"30 PRINT 3")
        Submit(session,"40 PRINT 4")
        Submit(session,"50 END")
        Submit(session,"DELETE -15:PRINT 999")
        Submit(session,"LIST 30")
        Submit(session,"DELETE .")
        Submit(session,"DELETE 40-")
        Assert.False(session:SubmitLine("DELETE 10-15",CancellationToken.None))
        Submit(session,"LIST")
        Submit(session,"DELETE")
        Submit(session,"LIST")
        VAR nl := Environment.NewLine
        Assert.Equal("30 PRINT 3"+nl+"Illegal function call"+nl+"20 PRINT 2"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RenumAndDeleteRetainHistoricalProtectedState() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
        TRY
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Submit(session,"10 GOTO 30")
            Submit(session,"20 PRINT 2")
            Submit(session,"30 PRINT 3")
            Submit(session,e"SAVE \""+filename+e"\",P")
            Submit(session,e"LOAD \""+filename+e"\"")
            Submit(session,"RENUM 100")
            Submit(session,"DELETE 110")
            Assert.False(session:SubmitLine("LIST",CancellationToken.None))
            Assert.False(session:SubmitLine("100 PRINT 1",CancellationToken.None))
            Submit(session,"RUN")
            Submit(session,e"SAVE \""+filename+e"\",P")
            Assert.True(BasicProgramCodec.Load(filename):IsProtected)
            Assert.EndsWith(" 3 "+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD EditReportsTheHistoricalArgumentErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 END")
        Assert.False(session:SubmitLine("EDIT",CancellationToken.None))
        Assert.False(session:SubmitLine("EDIT 65530",CancellationToken.None))
        Assert.False(session:SubmitLine("EDIT 10 EXTRA",CancellationToken.None))
        Assert.False(session:SubmitLine("EDIT 20",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal("Undefined line number"+nl+"Illegal function call"+nl+"Illegal function call"+nl+"Undefined line number"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FailedNumberedDeletionRetainsTheRequestedDot() AS VOID
        // MAIN stores DOT before searching for the line to delete.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 END")
        Assert.False(session:SubmitLine("30",CancellationToken.None))
        Submit(session,"LIST .")
        Assert.False(session:SubmitLine("EDIT .",CancellationToken.None))
        Assert.Equal("Undefined line number"+Environment.NewLine+"Undefined line number"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD SyntaxErrorInLineZeroDoesNotEnterAutomaticEdit() AS VOID
        // SCNEDT ERRED2 checks both direct mode and line zero.
        USING VAR input := StringReader{e"0 LET A\nRUN\nSYSTEM\n"}
        USING VAR output := StringWriter{}
        VAR runner := BasicInteractiveRunner{BasicTextTerminal{input,output}}
        runner:Run(NULL,CancellationToken.None)
        Assert.Contains("Syntax error in 0",output:ToString())
        Assert.DoesNotContain("LET A",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD TraceReportsLineEntriesAndNotInLineReturnsOrLoopChecks() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,e"10 GOSUB 30:PRINT \"A\":GOTO 50")
        Submit(session,e"30 PRINT \"B\";:RETURN")
        Submit(session,e"50 TROFF:PRINT \"C\"")
        Submit(session,"TRON:RUN")
        VAR nl := Environment.NewLine
        Assert.Equal("[10][30]BA"+nl+"[50]C"+nl,output:ToString())
        output:GetStringBuilder():Clear()
        Submit(session,"NEW")
        Submit(session,"10 WHILE A<2")
        Submit(session,"20 A=A+1")
        Submit(session,"30 WEND")
        Submit(session,"40 PRINT A")
        Submit(session,"TRON:RUN")
        Assert.Equal("[10][20][30][20][30][40] 2 "+nl,output:ToString())
        output:GetStringBuilder():Clear()
        Submit(session,"NEW")
        Submit(session,"10 PRINT 1")
        Submit(session,"RUN")
        Assert.Equal(" 1 "+nl,output:ToString())
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD
END CLASS
