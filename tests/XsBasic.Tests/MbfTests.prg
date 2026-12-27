USING System
USING System.Numerics
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS MbfTests
    [Fact];
    PUBLIC METHOD SingleAndDoubleByteLayout() AS VOID
        Assert.Equal(<BYTE>{0,0,0,129},BasicMbf.FromDouble(1,24):ToBytes())
        Assert.Equal(<BYTE>{0,0,192,129},BasicMbf.FromDouble(-1.5,24):ToBytes())
        VAR raw := <BYTE>{1,0,0,0,0,0,0,129}
        Assert.Equal(raw,BasicMbf.FromBytes(raw):ToBytes())
        Assert.Equal(0.0,BasicMbf.FromBytes(<BYTE>{255,255,255,0}):AsDouble())
        // The unused mantissa of an MBF zero can contain sprite bytes.
        Assert.Equal(<BYTE>{255,23,128,0},BasicMbf.FromBytes(<BYTE>{255,23,128,0}):ToBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD HalfwayRoundingToEven() AS VOID
        VAR denominator := BigInteger.One << 24
        Assert.Equal(<BYTE>{0,0,0,129},BasicMbf.FromRational(denominator+1,denominator,0,24):ToBytes())
        Assert.Equal(<BYTE>{2,0,0,129},BasicMbf.FromRational(denominator+3,denominator,0,24):ToBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD DoublePrecisionRetainsBitsBeyondIeeeDouble() AS VOID
        VAR precise := BasicValue{BasicMbf.FromBytes(<BYTE>{1,0,0,0,0,0,0,129})}
        VAR one := BasicValue{1,'#'}
        Assert.Equal(-1.0,BasicArithmetic.Binary(precise,">",one):Numeric())
        VAR delta := BasicArithmetic.Binary(precise,"-",one)
        Assert.Equal(<BYTE>{0,0,0,0,0,0,0,74},delta:AsMbf(56):ToBytes())
        VAR variables := BasicVariables{}
        variables:SetValue("D#",precise)
        Assert.Equal(precise:AsMbf(56):ToBytes(),variables:GetValue("D#"):AsMbf(56):ToBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD DecimalLiteralAndMbfArithmetic() AS VOID
        VAR literal := BasicArithmetic.ParseLiteral("1.00000000000000003#")
        Assert.Equal(<BYTE>{1,0,0,0,0,0,0,129},literal:AsMbf(56):ToBytes())
        VAR six := BasicArithmetic.Binary(BasicArithmetic.ParseLiteral("2#"),"*",BasicArithmetic.ParseLiteral("3#"))
        Assert.Equal(<BYTE>{0,0,0,0,0,0,64,131},six:AsMbf(56):ToBytes())
        VAR half := BasicArithmetic.Binary(BasicArithmetic.ParseLiteral("1"),"/",BasicArithmetic.ParseLiteral("2"))
        Assert.Equal(<BYTE>{0,0,0,128},half:AsMbf(24):ToBytes())
    END METHOD
END CLASS
