USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ErrorHandlingTests
    [Fact];
    PUBLIC METHOD TrapErrorAndResumeNextStatement() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine(e"10 ON ERROR GOTO 100:ERROR 5:PRINT \"after\":END",CancellationToken.None)
        session:SubmitLine("100 PRINT ERR;ERL:RESUME NEXT",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 5  10 "+Environment.NewLine+"after"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ResumeRetriesFailedStatement() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 ON ERROR GOTO 100",CancellationToken.None)
        session:SubmitLine("20 A=1/B:PRINT A:END",CancellationToken.None)
        session:SubmitLine("100 B=2:RESUME",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" .5 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DirectErrorRegistersAndRunReset() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("ERROR 6",CancellationToken.None))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",CancellationToken.None))
        session:SubmitLine("10 PRINT ERR;ERL",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("Overflow"+Environment.NewLine+" 6  65535 "+Environment.NewLine+" 0  0 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD HandlerCanDisableTrapAndReRaise() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 ON ERROR GOTO 100:ERROR 13:END",CancellationToken.None)
        session:SubmitLine("100 ON ERROR GOTO 0",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("Type mismatch in 10"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FallingOffHandlerReportsNoResume() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 ON ERROR GOTO 100:ERROR 5:END",CancellationToken.None)
        session:SubmitLine("100 PRINT ERR",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Contains("No RESUME",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DirectErrorTrappingAndResumeRetainReportedLine() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("100 PRINT ERR;ERL:RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("ON ERROR GOTO 100",cancellation))
        Assert.True(session:SubmitLine("ERROR 200:PRINT ERR;ERL",cancellation))
        Assert.True(session:SubmitLine("ON ERROR GOTO 0",cancellation))
        Assert.False(session:SubmitLine("ERROR 200",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        Assert.False(session:SubmitLine("ERROR 2",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 200  65535 "+nl+" 0  65535 "+nl+"Unprintable error"+nl+" 200  65535 "+nl+"Syntax error"+nl+" 0  65535 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NestedHandlerErrorKeepsItsOwnLineAndDisablesActiveFault() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:ERROR 5:END",cancellation))
        Assert.True(session:SubmitLine("100 ERROR 13",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        Assert.True(session:SubmitLine("ON ERROR GOTO 0",cancellation))
        Assert.False(session:SubmitLine("RESUME",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Type mismatch in 100"+nl+" 13  100 "+nl+"RESUME without error"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DisablingHandlerPreservesOriginalContinuationAndDot() AS VOID
        // GWMAIN ERRESM reissues the original diagnostic and retains the
        // saved statement so a corrected value can be used by CONT.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:A=1/B:PRINT A:END",cancellation))
        Assert.True(session:SubmitLine("100 ON ERROR GOTO 0",cancellation))
        Assert.False(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        Assert.True(session:SubmitLine("LIST .",cancellation))
        Assert.True(session:SubmitLine("B=2",cancellation))
        Assert.True(session:SubmitLine("CONT ignored",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Division by zero in 10"+nl+" 11  10 "+nl+"10 ON ERROR GOTO 100:A=1/B:PRINT A:END"+nl+" .5 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ResumeRetriesTheEnclosingInlineIfStatement() AS VOID
        // IFS enters GONE2 without creating a new SAVTXT boundary.
        USING VAR output := StringWriter{}
        USING VAR timeout := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"10 ON ERROR GOTO 100:A%=1:IF A% THEN ERROR 5 ELSE PRINT \"false\"",timeout:Token))
        Assert.True(session:SubmitLine(e"20 PRINT \"done\":END",timeout:Token))
        Assert.True(session:SubmitLine("100 A%=0:RESUME",timeout:Token))
        Assert.True(session:SubmitLine("RUN",timeout:Token))
        Assert.Equal("false"+Environment.NewLine+"done"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ResumeNextFromInlineElseUsesSavedStatementBoundary() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 ON ERROR GOTO 100:IF 0 THEN PRINT \"bad\" ELSE ERROR 5:PRINT \"bad\"",cancellation))
        Assert.True(session:SubmitLine(e"20 PRINT \"done\":END",cancellation))
        Assert.True(session:SubmitLine("100 RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.Equal("done"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StoppedHandlerAllowsDirectInspectionAndRelocatedResume() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 ON ERROR GOTO 100:ERROR 5:PRINT \"after\":END",cancellation))
        Assert.True(session:SubmitLine("100 STOP:RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        Assert.True(session:SubmitLine("STOP",cancellation))
        Assert.True(session:SubmitLine("RENUM 1000,0,10",cancellation))
        Assert.True(session:SubmitLine("CONT",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Break in 100"+nl+" 5  10 "+nl+"Break"+nl+"after"+nl+" 0  10 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD EndLeavesHandlerAndRetainsContinuation() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:ERROR 5:END",cancellation))
        Assert.True(session:SubmitLine(e"100 END:PRINT \"continued\":END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT ERR;ERL",cancellation))
        Assert.True(session:SubmitLine("ON ERROR GOTO 0",cancellation))
        Assert.False(session:SubmitLine("RESUME",cancellation))
        Assert.True(session:SubmitLine("CONT",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 5  10 "+nl+"RESUME without error"+nl+"continued"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RealOutOfMemoryClearsControlFramesButErrorStatementDoesNot() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:FOR I%=1 TO 2:ERROR 7:NEXT:PRINT I%:END",cancellation))
        Assert.True(session:SubmitLine("100 RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:FOR I%=1 TO 2:DIM A%(32767):NEXT:END",cancellation))
        Assert.True(session:SubmitLine("100 PRINT ERR:IF ERR=7 THEN RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("110 END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 3 "+nl+" 7 "+nl+" 1 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ContinueAfterImplicitEndAndRejectContinueInProgram() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 PRINT \"done\"",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine(e"CONT:PRINT \"bad\"",cancellation))
        Assert.True(session:SubmitLine(e"10 STOP:CONT:PRINT \"bad\"",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.False(session:SubmitLine("CONT",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("done"+nl+"Break in 10"+nl+"Can't continue in 10"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ClearResetsTrapRegistersAndContinuation() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:ERROR 5:STOP",cancellation))
        Assert.True(session:SubmitLine("100 RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("CLEAR:PRINT ERR;ERL",cancellation))
        Assert.False(session:SubmitLine("CONT",cancellation))
        Assert.False(session:SubmitLine("CLEAR ,-1",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Break in 10"+nl+" 0  0 "+nl+"Can't continue"+nl+"Out of memory"+nl,output:ToString())
    END METHOD
END CLASS
