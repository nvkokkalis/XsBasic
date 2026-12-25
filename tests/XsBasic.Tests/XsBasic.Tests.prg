USING Xunit
USING XsBasic.Core

NAMESPACE XsBasic.Tests

FUNCTION Start() AS VOID
END FUNCTION

PUBLIC CLASS ExpressionTests
    [Fact];
    PUBLIC METHOD MultiplicationPrecedesAddition() AS VOID
        VAR parser := BasicParser{BasicLexer.Tokenize("2+3*4"), BasicVariables{}, 0}
        Assert.Equal(14.0, parser:Expression(1):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD VariableNamesAreCaseInsensitive() AS VOID
        VAR variables := BasicVariables{}
        variables:SetValue("x%", BasicValue{12, '%'})
        Assert.Equal(12.0, variables:GetValue("X%"):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD StringColonRemainsInLiteral() AS VOID
        VAR tokens := BasicLexer.Tokenize(e"PRINT \"A:B\"")
        Assert.Equal(2, tokens:Count)
        Assert.Equal(e"\"A:B\"", tokens[1]:Text)
    END METHOD
END CLASS
