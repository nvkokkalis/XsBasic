USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SessionTests
    [Fact];
    PUBLIC METHOD NumberedProgramAndDirectMode() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("30 PRINT A",CancellationToken.None))
        Assert.True(session:SubmitLine("10 A=2+3*4",CancellationToken.None))
        Assert.True(session:SubmitLine("20 GOTO 30",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 14 "+Environment.NewLine, output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD SubroutineReturnsToNextStatement() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine(e"10 GOSUB 100:PRINT \"after\":END",CancellationToken.None)
        session:SubmitLine(e"100 PRINT \"sub\":RETURN",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("sub"+Environment.NewLine+"after"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiProgramRoundTrip() AS VOID
        VAR program := BasicProgram{}
        program:TryEdit(e"20 PRINT \"Hello\"")
        program:TryEdit("10 REM example")
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString()+".BAS")
        TRY
            BasicProgramCodec.SaveAscii(program,filename)
            VAR bytes := File.ReadAllBytes(filename)
            Assert.Equal((BYTE)26,bytes[bytes:Length-1])
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal("Hello"+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiProgramAcceptsMixedPhysicalLineEndings() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString()+".BAS")
        TRY
            File.WriteAllBytes(filename,BasicText.Encode(e"10 PRINT 1\n20 PRINT 2\r\n30 PRINT 3\n40 END\r\n"))
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            VAR nl := Environment.NewLine
            Assert.Equal(" 1 "+nl+" 2 "+nl+" 3 "+nl,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
    [Fact];
    PUBLIC METHOD SyntaxErrorsAreDeferredUntilReached() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("10 GOTO 30",CancellationToken.None))
        Assert.True(session:SubmitLine("20 PRINT (",CancellationToken.None))
        Assert.True(session:SubmitLine(e"30 PRINT \"OK\":END",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("OK"+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("RUN 20",CancellationToken.None))
        Assert.Contains(" in 20",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RunClearsVariables() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("A=42",CancellationToken.None)
        session:SubmitLine("10 PRINT A",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 0 "+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
