USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS MathCompatibilityTests
    [Theory];
    [InlineData("SQR(2)","F3043581")];
    [InlineData("EXP(1)","54F82D82")];
    [InlineData("LOG(2)","17723180")];
    [InlineData("SIN(1)","A56A5780")];
    [InlineData("COS(1)","41510A80")];
    [InlineData("TAN(1)","23594781")];
    [InlineData("ATN(1)","DC0F4980")];
    [InlineData("ATN(.5)","38636D7F")];
    [InlineData("2^.5","F3043581")];
    [InlineData("2^3^2","00000087")];
    PUBLIC METHOD SingleTranscendentalsUseTheSourceCoefficientRounding(source AS STRING, expected AS STRING) AS VOID
        // Independent evaluation of MATH1/MATH2's constants with rounding
        // after each multiply, add and divide, and the SQR integer root.
        VAR parser := BasicParser{BasicLexer.Tokenize(source),BasicVariables{},0}
        VAR result := parser:Expression(1)
        Assert.Equal('!',result:Kind)
        Assert.Equal(Convert.FromHexString(expected),result:Floating:ToBytes())
        Assert.Equal("",parser:Peek())
    END METHOD

    [Theory];
    [InlineData("SQR(2)","65DEF933F3043581")];
    [InlineData("EXP(1)","4BBBA25854F82D82")];
    [InlineData("SIN(1)","70674878A46A5780")];
    [InlineData("COS(1)","5D34A87D40510A80")];
    [InlineData("TAN(1)","2E1DF7E522594781")];
    [InlineData("2^.5","65DEF933F3043581")];
    [InlineData("ATN(1)","C26821A2DA0F4980")];
    [InlineData("LOG(2)","7ACFD1F717723180")];
    PUBLIC METHOD OptionalDoubleMathPreservesMathematicalPrecision(source AS STRING, expected AS STRING) AS VOID
        // Mathematical 56-bit rounding fixtures, pending authentic /D
        // differential results. The low bytes distinguish this from SP/IEEE.
        VAR bytes := Convert.FromHexString(expected)
        VAR pieces := STRING[]{bytes:Length}
        FOR VAR index := 0 UPTO bytes:Length-1
            pieces[index] := "CHR$("+bytes[index]:ToString()+")"
        NEXT
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal,BasicPrinters{},TRUE}
        Assert.True(session:SubmitLine("IF MKD$("+source+")<>"+String.Join("+",pieces)+" THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD BothStartupSpellingsSelectDoubleMath() AS VOID
        Assert.False(BasicHostOptions{STRING[]{0}}:DoubleMath)
        Assert.True(BasicHostOptions{<STRING>{"/d","demo.bas"}}:DoubleMath)
        Assert.True(BasicHostOptions{<STRING>{"demo.bas","--double"}}:DoubleMath)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"/D","--double"}} })
    END METHOD
END CLASS
