USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS LanguageTests
    [Theory];
    [InlineData("-1^2",-1.0)];
    [InlineData("2^3^2",64.0)];
    [InlineData("1 XOR 1 OR 1",0.0)];
    [InlineData("NOT 1=1",0.0)];
    [InlineData("2=<3",-1.0)];
    [InlineData("3><3",0.0)];
    [InlineData("&HFFFF",-1.0)];
    [InlineData("&O10",8.0)];
    [InlineData("5.5 MOD 4",2.0)];
    [InlineData("5.5\2",3.0)];
    [InlineData("1.5 AND 3",2.0)];
    PUBLIC METHOD ReferenceExpressions(source AS STRING, expected AS REAL8) AS VOID
        VAR parser := BasicParser{BasicLexer.Tokenize(source),BasicVariables{},0}
        Assert.Equal(expected,parser:Expression(1):Numeric())
        Assert.Equal("",parser:Peek())
    END METHOD

    [Fact];
    PUBLIC METHOD ReservedWordPrefixesRemainIdentifiers() AS VOID
        VAR tokens := BasicLexer.Tokenize("FRECKLE%=1:GO TO 20")
        Assert.Equal(BasicTokenKind.Identifier,tokens[0]:Kind)
        Assert.Equal("FRECKLE%",tokens[0]:Text)
        Assert.Equal("GOTO",tokens[4]:Text)
    END METHOD

    [Fact];
    PUBLIC METHOD DataAndCommentsPreserveSourceText() AS VOID
        VAR tokens := BasicLexer.Tokenize(e"DATA \"A:B\",PRINT:REM Keep: Case")
        Assert.Equal(BasicTokenKind.DataText,tokens[1]:Kind)
        Assert.Equal(e" \"A:B\",PRINT",tokens[1]:Text)
        Assert.Equal(BasicTokenKind.Comment,tokens[4]:Kind)
        Assert.Equal(" Keep: Case",tokens[4]:Text)
    END METHOD

    [Fact];
    PUBLIC METHOD DoubleExponentAndIntegerPromotion() AS VOID
        Assert.Equal('#',BasicArithmetic.ParseLiteral("1D2"):Kind)
        Assert.Equal('%',BasicArithmetic.ParseLiteral("32767"):Kind)
        VAR result := BasicArithmetic.Binary(BasicArithmetic.ParseLiteral("32767"),"+",BasicArithmetic.ParseLiteral("1"))
        Assert.Equal('!',result:Kind)
        Assert.Equal(32768.0,result:Numeric())
    END METHOD
END CLASS
