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
END CLASS
