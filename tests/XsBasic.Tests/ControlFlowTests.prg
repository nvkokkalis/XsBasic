USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ControlFlowTests
    [Fact];
    PUBLIC METHOD NestedForAndWhileLoops() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR lines := <STRING>{"10 S%=0","20 FOR I%=1 TO 3","30 FOR J%=1 TO 2:S%=S%+I%:NEXT J%","40 NEXT I%","50 WHILE S%>10:S%=S%-1:WEND","60 PRINT S%"}
        FOREACH line AS STRING IN lines
            Assert.True(session:SubmitLine(line,CancellationToken.None))
        NEXT
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 10 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DirectForNegativeStepAndSkippedLoop() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"FOR I%=3 TO 1 STEP -1:PRINT I%;:NEXT:PRINT",CancellationToken.None))
        Assert.True(session:SubmitLine(e"FOR I%=2 TO 1:PRINT \"bad\":NEXT:PRINT \"done\"",CancellationToken.None))
        Assert.Equal(" 3  2  1 "+Environment.NewLine+"done"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NestedIfElseAndCalculatedGosub() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine(e"10 IF 0 THEN IF 1 THEN PRINT \"bad\" ELSE PRINT \"bad\" ELSE PRINT \"good\"",CancellationToken.None)
        session:SubmitLine(e"20 ON 2 GOSUB 100,200:PRINT \"after\":END",CancellationToken.None)
        session:SubmitLine(e"100 PRINT \"bad\":RETURN",CancellationToken.None)
        session:SubmitLine(e"200 PRINT \"sub\":RETURN",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("good"+Environment.NewLine+"sub"+Environment.NewLine+"after"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StopAndContinueWithinProgramLine() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine(e"10 PRINT \"before\":STOP:PRINT \"after\"",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.True(session:SubmitLine("CONT",CancellationToken.None))
        Assert.Equal("before"+Environment.NewLine+"Break in 10"+Environment.NewLine+"after"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD MissingForCloserFailsBeforeBody() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 FOR I=1 TO 2",CancellationToken.None)
        session:SubmitLine(e"20 PRINT \"bad\"",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("FOR without NEXT in 10"+Environment.NewLine,output:ToString())
    END METHOD
    [Fact];
    PUBLIC METHOD CombinedNextAndSkippedInnerLoop() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("FOR I%=1 TO 2:FOR J%=1 TO 2:PRINT I%;J%:NEXT J%,I%",CancellationToken.None))
        Assert.True(session:SubmitLine(e"FOR I%=1 TO 2:FOR J%=2 TO 1:PRINT \"bad\":NEXT J%,I%:PRINT \"done\"",CancellationToken.None))
        Assert.Equal(" 1  1 "+Environment.NewLine+" 1  2 "+Environment.NewLine+" 2  1 "+Environment.NewLine+" 2  2 "+Environment.NewLine+"done"+Environment.NewLine,output:ToString())
    END METHOD

    [Theory];
    [InlineData("THEN")];
    [InlineData("GOTO")];
    PUBLIC METHOD ConditionalCompoundStatementsMatchNestedForLoops(branch AS STRING) AS VOID
        // The later IF reference makes THEN and GOTO interchangeable.
        // Count FOR entries even in nested conditionals before matching a
        // combined NEXT, without evaluating the condition during scanning.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        FOREACH line AS STRING IN <STRING>{"10 FOR I%=1 TO 2",;
                "20 IF 1 "+branch+" IF 0 THEN ERROR 5 ELSE FOR J%=1 TO 2",;
                "30 WRITE I%,J%","40 NEXT J%,I%"}
            Assert.True(session:SubmitLine(line,cancellation))
        NEXT
        Assert.True(session:SubmitLine("RUN",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("1,1"+nl+"1,2"+nl+"2,1"+nl+"2,2"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD SkippedLoopsCountConditionalGotoEntries() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        FOREACH line AS STRING IN <STRING>{"10 FOR I%=2 TO 1",;
                "20 IF 1 GOTO FOR J%=1 TO 2","30 ERROR 5","40 NEXT J%,I%",;
                "50 WHILE 0","60 IF 1 GOTO WHILE 1","70 WEND","80 ERROR 5","90 WEND","100 WRITE I%"}
            Assert.True(session:SubmitLine(line,cancellation))
        NEXT
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.Equal("2"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ConditionalGotoCanIntroduceLoopClosers() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("FOR I%=1 TO 2:IF 1 GOTO NEXT I%:WRITE I%",cancellation))
        Assert.True(session:SubmitLine("I%=0:WHILE I%<2:I%=I%+1:IF 1 GOTO WEND:WRITE I%",cancellation))
        Assert.Equal("3"+Environment.NewLine+"2"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD WhileValidatesTheReachedTerminatorAfterManagingItsFrame() AS VOID
        // FIVEO FNWEND/FLSWHL return through NEWSTT after frame changes.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        USING VAR timeout := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        VAR cancel := timeout:Token
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 I%=0","30 WHILE 0 PRINT",;
            "40 ERROR 5","50 WEND",e"60 WRITE \"AFTER1\"","70 WHILE I%=0 PRINT","80 I%=1",;
            "90 WEND",e"100 WRITE \"AFTER2\",I%","110 WHILE 0","120 ERROR 5",;
            e"130 WEND PRINT:WRITE \"AFTER3\"","140 END","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat(e"\"AFTER1\"",nl,"2,70",nl,e"\"AFTER2\",1",nl,"2,130",nl,e"\"AFTER3\"",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD WendReevaluationRetainsTrueFrameAndReportsTheConditionLine() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        USING VAR timeout := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        VAR cancel := timeout:Token
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 WHILE I%<2 PRINT",;
            "30 I%=I%+1","40 WEND","50 WRITE I%,N%:END",;
            "900 N%=N%+1:WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("2,20",nl,"2,20",nl,"2,2",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ExecutedWendChecksItsTerminatorBeforeRemovingTheFrame() AS VOID
        // FIVEO WEND checks its terminator before FNDWND. Repair the trailing
        // token while stopped in the handler and resume the original WEND.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        VAR program := BasicProgram{}
        VAR lines := <BasicProgramLine>{BasicProgramLine{10,"ON ERROR GOTO 900"},;
            BasicProgramLine{20,"WHILE I%=0"},BasicProgramLine{30,"I%=1"},;
            BasicProgramLine{40,"WEND PRINT"},BasicProgramLine{50,"WRITE I%:END"},;
            BasicProgramLine{900,"STOP:RESUME"}}
        FOREACH entry AS BasicProgramLine IN lines
            program:StoreLine(entry)
            Assert.True(session:SubmitLine(entry:Listing,cancel))
        NEXT
        VAR guestImage := BasicProgramImage{program}
        Assert.True(BasicKeywords.TryGetCode("PRINT",OUT VAR printCode))
        VAR offset := Array.IndexOf(lines[3]:Encoded,(BYTE)printCode)
        Assert.True(offset >= 0)
        VAR pointer := guestImage:BodyAddresses[40]+offset
        Assert.True(session:SubmitLine("RUN",cancel))
        Assert.True(session:SubmitLine("IF ERR<>2 OR ERL<>40 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE "+pointer:ToString()+",58",cancel))
        Assert.True(session:SubmitLine("CONT",cancel))
        Assert.Equal("Break in 900"+Environment.NewLine+"1"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ForConvertsTheInitialValueAndRequiresToBeforeRejectingLoopType() AS VOID
        // GWMAIN FOR calls DOCNVF before requiring TO and checking GETYPR.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
            e"20 X#=99:Y$=\"OLD\":A=RND(-1):B=RND(1):A=RND(-1)",;
            "30 FOR X#=RND(1) TO 2","40 WRITE X#,RND(0)=B","50 FOR Y$",;
            e"60 FOR Y$=\"A\"","70 FOR Y$=1",e"80 FOR Y$=\"A\" TO 1/0",;
            "90 WRITE Y$:END","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("13,30",nl,"99,-1",nl,"2,50",nl,"2,60",nl,;
            "13,70",nl,"13,80",nl,e"\"OLD\"",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD OrdinaryGotoTargetsDoNotIntroduceLoopEntries() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        // The skipped body is never executed. GOTO here is an ordinary
        // jump, so the following keyword is not a matching loop closer.
        Assert.True(session:SubmitLine("FOR I%=2 TO 1:GOTO NEXT I%:ERROR 5:NEXT I%:WRITE I%",CancellationToken.None))
        Assert.Equal("2"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ReturnDiscardsBothLoopKindsAboveItsOwnGosub() AS VOID
        // GWMAIN RETURN and FNDFOR skip FOR and WHILE frames together.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 FOR I%=1 TO 2:GOSUB 100:NEXT:PRINT I%:END",cancellation))
        Assert.True(session:SubmitLine("100 WHILE 1:FOR J%=1 TO 2:RETURN:NEXT J%:WEND",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.Equal(" 3 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NextAndWendCannotCrossASubroutineFrame() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 FOR I%=1 TO 2:GOSUB 100:NEXT:END",cancellation))
        Assert.True(session:SubmitLine("100 NEXT I%:RETURN",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.Equal("NEXT without FOR in 100"+Environment.NewLine,output:ToString())
        output:GetStringBuilder():Clear()
        Assert.True(session:SubmitLine("10 WHILE 1:GOSUB 100:WEND:END",cancellation))
        Assert.True(session:SubmitLine("100 WEND:RETURN",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.Equal("WEND without WHILE in 100"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ForValidatesItsMatchingNextBeforeEnteringBody() AS VOID
        // NEXT86 NXTTXT comparison and NEXTS deferred initial assignment.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 I%=9:FOR I%=1 TO 2:PRINT \"bad\"",cancellation))
        Assert.True(session:SubmitLine("20 NEXT J%",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT I%",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("NEXT without FOR in 20"+nl+" 9 "+nl,output:ToString())
        output:GetStringBuilder():Clear()
        Assert.True(session:SubmitLine("10 FOR I%=1 TO 2:GOTO 30",cancellation))
        Assert.True(session:SubmitLine("20 NEXT I%",cancellation))
        Assert.True(session:SubmitLine("30 NEXT I%",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.Equal("NEXT without FOR in 30"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD WendDiscardsNewerForFrames() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        FOREACH line AS STRING IN <STRING>{"10 I%=0:WHILE I%<1","20 FOR J%=1 TO 2:I%=I%+1:GOTO 40","30 NEXT J%","40 WEND","50 NEXT J%"}
            Assert.True(session:SubmitLine(line,cancellation))
        NEXT
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.Equal("NEXT without FOR in 50"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD CalculatedJumpsSkipTargetsAndReturnAtStatementBoundary() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"100 PRINT \"sub\":RETURN",cancellation))
        Assert.True(session:SubmitLine(e"ON 2 GOSUB ,100,NONEXISTENT:PRINT \"after\"",cancellation))
        Assert.True(session:SubmitLine(e"ON 0 GOTO 999,,888:PRINT \"zero\"",cancellation))
        Assert.True(session:SubmitLine(e"GOSUB 100 EXTRA:PRINT \"direct\"",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("sub"+nl+"after"+nl+"zero"+nl+"sub"+nl+"direct"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RenumberRelocatesMixedSuspendedFramesAndNextItems() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 FOR I%=1 TO 2:GOSUB 100:NEXT:PRINT I%:END",cancellation))
        Assert.True(session:SubmitLine("100 WHILE 1:STOP:RETURN:WEND",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("RENUM 1000,0,10",cancellation))
        Assert.True(session:SubmitLine("CONT",cancellation))
        Assert.True(session:SubmitLine("CONT",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Break in 100"+nl+"Break in 1010"+nl+" 3 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD IntegerNextOverflowRetainsPreviousLoopValue() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.False(session:SubmitLine("FOR I%=32767 TO 32767:NEXT",cancellation))
        Assert.True(session:SubmitLine("PRINT I%",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Overflow"+nl+" 32767 "+nl,output:ToString())
    END METHOD
END CLASS
