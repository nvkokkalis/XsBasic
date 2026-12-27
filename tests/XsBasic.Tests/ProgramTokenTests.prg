USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ProgramTokenTests
    [Fact];
    PUBLIC METHOD ListingExpandsTokensAndPreservesLiteralText() AS VOID
        // GWMAIN CRUNCH and GWLIST BUFLIN: hidden ELSE/REM/WHILE
        // tokens disappear from LIST, while DATA and remarks retain case.
        VAR program := BasicProgram{}
        Assert.True(program:TryEdit(e"10  if a then go to 30 else ?\"Hi\":rem LowEr"))
        Assert.True(program:TryEdit(e"20 while a<2: data \"a:b\",MiXeD:'Keep Case"))
        Assert.Equal(e" IF A THEN GOTO 30 ELSE PRINT\"Hi\":REM LowEr",program:GetLine(10):Source)
        Assert.Equal(e"WHILE A<2: DATA \"a:b\",MiXeD:'Keep Case",program:GetLine(20):Source)
        Assert.True(program:TryEdit("20    "))
        Assert.Null(program:GetLine(20))
    END METHOD

    [Fact];
    PUBLIC METHOD StoredLiteralsKeepPrecisionBeyondTheListing() AS VOID
        // The FOUT 16-digit listing of this value is 1#, but its
        // exact MBF mantissa differs from 1 by one bit.
        VAR entry := BasicProgramLine{10,"A#=1.00000000000000003#"}
        Assert.Equal("A#=1#",entry:Source)
        VAR literal := entry:Tokens[2]:LiteralValue
        Assert.NotNull(literal)
        Assert.Equal(<BYTE>{1,0,0,0,0,0,0,129},literal:Floating:ToBytes())
        VAR parser := BasicParser{entry:Tokens,BasicVariables{},2}
        Assert.Equal(literal:Floating:ToBytes(),parser:Expression(1):Floating:ToBytes())
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("10 A#=1.00000000000000003#:PRINT A#-1#>0",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("-1 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StoredNumbersListTheirBasicTypesAndRadices() AS VOID
        VAR entry := BasicProgramLine{10,"? 00001,2.0,3#, &h00ff,&o0010,00010"}
        Assert.Equal("PRINT 1,2!,3#, &HFF,&O10,10",entry:Source)
        Assert.Equal('%',entry:Tokens[1]:LiteralValue:Kind)
        Assert.Equal('!',entry:Tokens[3]:LiteralValue:Kind)
        Assert.Equal('#',entry:Tokens[5]:LiteralValue:Kind)
    END METHOD

    [Fact];
    PUBLIC METHOD ProgramLineBufferLimitIsCheckedBeforeInsertion() AS VOID
        VAR program := BasicProgram{}
        VAR error := Assert.Throws<BasicRuntimeException>({ => program:TryEdit("10 REM "+String{'A',249}) })
        Assert.Equal(23,error:Code)
        Assert.Null(program:GetLine(10))
    END METHOD

    [Fact];
    PUBLIC METHOD ApostropheRemarksTerminateStatementsInDirectAndStoredModes() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("PRINT 1 'direct remark",CancellationToken.None))
        Assert.True(session:SubmitLine("10 A=2'stored remark",CancellationToken.None))
        Assert.True(session:SubmitLine("20 PRINT A'another remark",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 1 "+Environment.NewLine+" 2 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD OversizedLineReferencesAreSyntaxErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("10 GOTO 99999999999",CancellationToken.None))
        Assert.False(session:SubmitLine("RUN 99999999999",CancellationToken.None))
        Assert.Equal("Syntax error"+Environment.NewLine+"Syntax error"+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
