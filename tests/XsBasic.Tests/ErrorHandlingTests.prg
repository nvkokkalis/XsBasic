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
END CLASS
