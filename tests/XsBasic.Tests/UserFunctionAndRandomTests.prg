USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS UserFunctionAndRandomTests
    [Fact];
    PUBLIC METHOD DefaultSequenceAndRepeatAreDeterministic() AS VOID
        VAR generator := BasicRandom{}
        VAR one := BasicValue{1,'%'}
        VAR zero := BasicValue{0,'%'}
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(one):Numeric())
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(zero):Numeric())
        Assert.Equal(10936412.0/16777216.0,generator:NextValue(one):Numeric())
        generator:Reset()
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(one):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD NegativeSeedUsesMantissaAndRandomizeUsesHighWord() AS VOID
        VAR generator := BasicRandom{}
        Assert.Equal(10919619.0/16777216.0,generator:NextValue(BasicValue{-1,'%'}):Numeric())
        Assert.Equal(10919619.0/16777216.0,generator:NextValue(BasicValue{-2,'%'}):Numeric())
        generator:Reset()
        generator:Randomize(BasicValue{1234,'%'})
        Assert.Equal(15462349.0/16777216.0,generator:NextValue(BasicValue{0,'%'}):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD UserFunctionsHaveIsolatedParametersAndGlobalAccess() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 A=100:DEF FNA(A)=A*2:DEF FNB(B)=FNA(B)+A",CancellationToken.None)
        session:SubmitLine("20 DEF FNX%(N%)=N%*3:PRINT FNB(3);A;FNX%(2)",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 106  100  6 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD UndefinedAndRecursiveFunctionsProduceBasicErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("PRINT FNA(1)",CancellationToken.None))
        Assert.False(session:SubmitLine("DEF FNA(X)=X",CancellationToken.None))
        session:SubmitLine("10 DEF FNA(X)=FNA(X):PRINT FNA(1)",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("Undefined user function"+Environment.NewLine+"Illegal direct"+Environment.NewLine+"Out of memory in 10"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RunResetsRandomSequence() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 PRINT RND;RND(0)",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        VAR expected := " .1213501  .1213501 "+Environment.NewLine
        Assert.Equal(expected+expected,output:ToString())
    END METHOD
END CLASS
