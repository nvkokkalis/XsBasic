USING System
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS FunctionTests
    PRIVATE STATIC METHOD Evaluate(source AS STRING) AS BasicValue
        VAR parser := BasicParser{BasicLexer.Tokenize(source),BasicVariables{},0}
        VAR result := parser:Expression(1)
        Assert.Equal("",parser:Peek())
        RETURN result
    END METHOD

    [Theory];
    [InlineData("ABS(-2)",2.0)];
    [InlineData("INT(-1.5)",-2.0)];
    [InlineData("FIX(-1.5)",-1.0)];
    [InlineData("CINT(-1.5)",-2.0)];
    [InlineData("SQR(81)",9.0)];
    [InlineData("SGN(-3)",-1.0)];
    [InlineData("LEN(CHR$(255))",1.0)];
    [InlineData("ASC(CHR$(255))",255.0)];
    [InlineData(e"INSTR(3,\"ABABA\",\"AB\")",3.0)];
    [InlineData(e"VAL(\" 1 0X\")",10.0)];
    [InlineData("CVI(MKI$(-32768))",-32768.0)];
    [InlineData("CVS(MKS$(1.5))",1.5)];
    [InlineData("CVD(MKD$(1.5#))",1.5)];
    [InlineData("LEN(MKS$(1))",4.0)];
    [InlineData("LEN(MKD$(1))",8.0)];
    PUBLIC METHOD NumericAndConversionFunctions(source AS STRING, expected AS REAL8) AS VOID
        Assert.Equal(expected,Evaluate(source):Numeric())
    END METHOD

    [Theory];
    [InlineData(e"LEFT$(\"ABCDE\",2)","AB")];
    [InlineData(e"RIGHT$(\"ABCDE\",2)","DE")];
    [InlineData(e"MID$(\"ABCDE\",2,3)","BCD")];
    [InlineData(e"MID$(\"ABCDE\",9)","")];
    [InlineData(e"STRING$(3,\"AB\")","AAA")];
    [InlineData("SPACE$(3)","   ")];
    [InlineData("HEX$(-1)","FFFF")];
    [InlineData("OCT$(-1)","177777")];
    [InlineData("STR$(.5)"," .5")];
    [InlineData("STR$(.00000001)"," 1E-08")];
    [InlineData("STR$(1D20)"," 1D+20")];
    PUBLIC METHOD StringAndFormatFunctions(source AS STRING, expected AS STRING) AS VOID
        Assert.Equal(expected,Evaluate(source):StringValue())
    END METHOD

    [Fact];
    PUBLIC METHOD AllCp437BytesRoundTrip() AS VOID
        VAR bytes := BYTE[]{256}
        FOR VAR index := 0 UPTO 255
            bytes[index] := (BYTE)index
        NEXT
        Assert.Equal(bytes,BasicText.Encode(BasicText.Decode(bytes)))
    END METHOD

    [Fact];
    PUBLIC METHOD DoublePackPreservesLowBits() AS VOID
        VAR value := Evaluate("CVD(MKD$(1.00000000000000003#))")
        Assert.Equal(<BYTE>{1,0,0,0,0,0,0,129},value:AsMbf(56):ToBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD ValUsesTheNumericPrefixAndPreservesExplicitTypes() AS VOID
        Assert.Equal(1.0,Evaluate(e"VAL(\"&H1 0\")"):Numeric())
        Assert.Equal('!',Evaluate(e"VAL(\"1.234567890123456!\")"):Kind)
        Assert.Equal('%',Evaluate(e"VAL(\"\")"):Kind)
    END METHOD
END CLASS
