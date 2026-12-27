USING System
USING System.Numerics
USING System.IO
USING System.Threading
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

    [Fact];
    PUBLIC METHOD FinPromotesBeforeScalingAndConsumesPercentWithoutCoercion() AS VOID
        // MATH2 FIDIG/FINE: the eighth significant digit promotes to double,
        // an E marker does not reduce an already-double significand, and %
        // merely terminates the numeric input.
        Assert.Equal('#',BasicArithmetic.ParseLiteral("12345678E0"):Kind)
        Assert.Equal('!',BasicArithmetic.ParseLiteral("1.5%"):Kind)
        Assert.Equal(1.5,BasicArithmetic.ParseLiteral("1.5%"):Numeric())
        Assert.Equal('%',BasicArithmetic.ParseLiteral("-32768"):Kind)
        Assert.Equal('#',BasicArithmetic.ParseLiteral(".D"):Kind)
        Assert.Equal(0.0,BasicArithmetic.ParseLiteral("1E-99999"):Numeric())
        Assert.Equal(0.0,BasicArithmetic.ParseLiteral("0D99999"):Numeric())
        Assert.Equal(6,Assert.Throws<BasicRuntimeException>({ => BasicArithmetic.ParseLiteral("&H00000") }):Code)
        Assert.Equal(2,Assert.Throws<BasicRuntimeException>({ => BasicArithmetic.ParseLiteral("&O8") }):Code)
    END METHOD

    [Fact];
    PUBLIC METHOD FloatingFaultsRecoverAtTheOperationAndPreserveTheirSignAndType() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        // MATH1 DOINF uses signed maximal MBF values; the diagnostic does
        // not update the ordinary ERR register unless an error is trapped.
        Assert.True(session:SubmitLine("A!=1/0:B!=-1/0:C#=1D38*10#",cancel))
        Assert.True(session:SubmitLine("M$=CHR$(255)+CHR$(255)+CHR$(127)+CHR$(255):IF MKS$(A!)<>M$ THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF MKS$(B!)<>STRING$(4,255) OR MKD$(C#)<>STRING$(6,255)+CHR$(127)+CHR$(255) THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF ERR<>0 OR ERL<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF -32768\-1<>32768! OR 0 MOD 0<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("A!=1E99999:IF MKS$(A!)<>M$ THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("A%=CINT(32768)",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal("Division by zero"+nl+"Division by zero"+nl+"Overflow"+nl+"Overflow"+nl+"Overflow"+nl,output:ToString())
    END METHOD
END CLASS
