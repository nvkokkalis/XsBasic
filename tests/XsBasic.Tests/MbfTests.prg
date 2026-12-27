USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Numerics
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS MbfTests
    // Independent exact-rational vectors. Decode each operand as an integer
    // numerator and a power-of-two denominator, combine using integer
    // arithmetic, normalize to [1,2), and round the resulting mantissa to
    // nearest even before encoding the expected bytes. The fixed operands
    // include signed cancellation, adjacent values, halfway points, large
    // exponent gaps and underflow, plus deterministic pseudo-random pairs.
    // Expected results were calculated outside the interpreter.
    [Theory];
    [InlineData("00000081","01000081","00000082","0000806A","01000081","FEFF7F80")];
    [InlineData("00000081","00008081","00000000","00000082","00008081","00008081")];
    [InlineData("01000081","00000069","02000081","00000081","01000069","01000099")];
    [InlineData("FFFFFF81","00008069","00008082","FEFFFF81","FFFF7F69","FFFF7F99")];
    [InlineData("0000407E","0000C07E","00000000","0000407F","0000907C","00008081")];
    [InlineData("00000001","00000080","00000080","00008080","00000000","00000002")];
    [InlineData("2500801D","0D00004F","0D00004F","0D00804F","00000000","1800804F")];
    [InlineData("FFFFFFBD","07008045","FFFFFFBD","FFFFFFBD","06000082","F1FF7FF9")];
    [InlineData("030080A0","010000A0","0000808A","020080A1","040080BF","02008081")];
    [InlineData("11000076","13008099","13008099","13000099","2400808E","FCFFFF5D")];
    [InlineData("00BC4667","196D0488","196D0488","196D8488","439B4D6E","8A174060")];
    [InlineData("06D25789","D7702DA3","D7702DA3","D770ADA3","0F3812AC","BE461F67")];
    [InlineData("DC16A4A2","A5C1DA7F","DC16A4A2","DC16A4A2","96370CA1","950640A3")];
    [InlineData("029CE876","031FBA92","031FBA92","031F3A92","871D2988","9AF81F65")];
    [InlineData("F8A659A0","710CAEA4","0272A0A4","E0A63BA4","10FA93C4","3911A07D")];
    [InlineData("3E114B71","6FB1F174","474FD874","CB890575","FAB7BF65","7B16D77D")];
    [InlineData("54A8859B","7DB94DA1","DCA24BA1","1ED0CFA1","46D1D6BB","3152A67A")];
    [InlineData("BA8DE19A","1B34565F","BA8DE19A","BA8DE19A","62BABC79","4AC886BC")];
    [InlineData("0000000000000081","0100000000000081","0000000000000082","000000000000804A","0100000000000081","FEFFFFFFFFFF7F80")];
    [InlineData("0000000000000081","0000000000008081","0000000000000000","0000000000000082","0000000000008081","0000000000008081")];
    [InlineData("0100000000000081","0000000000000049","0200000000000081","0000000000000081","0100000000000049","01000000000000B9")];
    [InlineData("FFFFFFFFFFFFFF81","0000000000008049","0000000000008082","FEFFFFFFFFFFFF81","FFFFFFFFFFFF7F49","FFFFFFFFFFFF7FB9")];
    [InlineData("000000000000407E","000000000000C07E","0000000000000000","000000000000407F","000000000000907C","0000000000008081")];
    [InlineData("0000000000000001","0000000000000080","0000000000000080","0000000000008080","0000000000000000","0000000000000002")];
    [InlineData("250000000000801D","0D0000000000004F","DAFFFFFFFFFF7F4E","2D0000000000804F","0000000000000000","180000000000804F")];
    [InlineData("FFFFFFFFFFFFFFBD","0700000000008045","FFFFFFFFFFFFFFBD","FFFFFFFFFFFFFFBD","0600000000000082","F1FFFFFFFFFF7FF9")];
    [InlineData("03000000000080A0","01000000000000A0","000000000000806A","02000000000080A1","04000000000080BF","0200000000008081")];
    [InlineData("1100000000000076","1300000000008099","2600E0FFFFFFFF98","1300100000000099","240000000000808E","FCFFFFFFFFFFFF5D")];
    [InlineData("F096FD9F07BA1A9D","C974699C638D7F9D","DC85339EB5234D9E","B2BBD7F8B7A6C99C","6DC40A43C2741ABA","4E9E0D0E6CFF1A80")];
    [InlineData("76ADAB3C31EA0789","07F3E7AFE9B3385D","01B9AB3C31EA0789","EBA1AB3C31EA0789","E3BB276BB01F4465","4868E4BB1D613CAC")];
    [InlineData("CC2E6A83C0BE9A91","552ADD2586B7BD6A","3BAA6B83C0BE9A91","5DB36883C0BE9A91","A7B8BE26875B657A","A0F0882051CF50A7")];
    [InlineData("724C027298FC8476","337A1177FCACB460","4E3EB6449BFC8476","965A4E9F95FC8476","488D2D1AF0B63B55","39B474ABE46D3C96")];
    [InlineData("E86BA3BCE7716C76","21063D28F354925A","B51C7EB3E7716C76","1BBBC8C5E7716C76","3C3AE81E6C278750","5C26B553F9D2CE9D")];
    [InlineData("AE86934EF49F1E84","9F95D3610FFCCF65","8F8EF34CF49F1E84","CD7E3350F49F1E84","D8A9038885DF8069","ABD96F11B83EC39F")];
    [InlineData("448A4CCB726FF989","2D7421F8DE6C6B70","C81A9655726FF989","C0F90241736FF989","482377A56263E579","5ACDD7D9029E879A")];
    [InlineData("2AB81E35B1FED787","4B51B123EBBC267E","81DF8CBF52ABD787","D390B0AA0F52D887","A7077F578CAE8C85","7DBF8C4D2AD0A58A")];
    PUBLIC METHOD SignedArithmeticMatchesIndependentRationalVectors(leftHex AS STRING, rightHex AS STRING, sumHex AS STRING, differenceHex AS STRING, productHex AS STRING, quotientHex AS STRING) AS VOID
        VAR isDouble := leftHex:Length == 16
        VAR suffix := IIF(isDouble,"#","!")
        VAR decodeFunction := IIF(isDouble,"CVD","CVS")
        VAR encodeFunction := IIF(isDouble,"MKD$","MKS$")
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        VAR initialize := "A"+suffix+"="+decodeFunction+"("+ByteExpression(leftHex)+"):B"+suffix+"="+decodeFunction+"("+ByteExpression(rightHex)+")"
        Assert.True(session:SubmitLine(initialize,cancel),initialize)
        VAR operators := <STRING>{"+","-","*","/"}
        VAR results := <STRING>{sumHex,differenceHex,productHex,quotientHex}
        FOR VAR index := 0 UPTO operators:Length-1
            VAR expression := "IF "+encodeFunction+"(A"+suffix+operators[index]+"B"+suffix+")<>"+ByteExpression(results[index])+" THEN ERROR 5"
            Assert.True(session:SubmitLine(expression,cancel),leftHex+" "+operators[index]+" "+rightHex+" = "+results[index])
        NEXT
    END METHOD

    PRIVATE STATIC METHOD ByteExpression(hex AS STRING) AS STRING
        VAR components := List<STRING>{}
        FOREACH character AS BYTE IN Convert.FromHexString(hex)
            components:Add("CHR$("+character:ToString(CultureInfo.InvariantCulture)+")")
        NEXT
        RETURN String.Join("+",components)
    END METHOD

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
    PUBLIC METHOD ExponentLimitsAndRoundingCarryAreByteExact() AS VOID
        // MATH2 NORMS/NORMD and ROUND: normalized exponents 1..255,
        // a hidden high mantissa bit, and carry into the next exponent.
        Assert.Equal(<BYTE>{0,0,0,1},BasicMbf.FromRational(BigInteger.One,BigInteger.One,-128,24):ToBytes())
        Assert.Equal(<BYTE>{0,0,0,0},BasicMbf.FromRational(BigInteger.One,BigInteger.One,-129,24):ToBytes())
        Assert.Equal(<BYTE>{0,0,0,255},BasicMbf.FromRational(BigInteger.One,BigInteger.One,126,24):ToBytes())
        Assert.Equal(6,Assert.Throws<BasicRuntimeException>({ => BasicMbf.FromRational(BigInteger.One,BigInteger.One,127,24) }):Code)
        VAR singleDenominator := BigInteger.One << 24
        Assert.Equal(<BYTE>{0,0,0,130},BasicMbf.FromRational(singleDenominator*2-1,singleDenominator,0,24):ToBytes())
        VAR doubleDenominator := BigInteger.One << 56
        Assert.Equal(<BYTE>{0,0,0,0,0,0,0,129},BasicMbf.FromRational(doubleDenominator+1,doubleDenominator,0,56):ToBytes())
        Assert.Equal(<BYTE>{2,0,0,0,0,0,0,129},BasicMbf.FromRational(doubleDenominator+3,doubleDenominator,0,56):ToBytes())
        Assert.Equal(<BYTE>{0,0,0,0,0,0,128,130},BasicMbf.FromRational(-(doubleDenominator*2-1),doubleDenominator,0,56):ToBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD ExactRationalArithmeticUsesAllMantissaBits() AS VOID
        VAR third := BasicArithmetic.Binary(BasicValue{1,'%'}, "/", BasicValue{3,'%'})
        Assert.Equal(<BYTE>{171,170,42,127},third:Floating:ToBytes())
        VAR doubleThird := BasicArithmetic.Binary(BasicValue{1,'#'}, "/", BasicValue{3,'%'})
        Assert.Equal(<BYTE>{171,170,170,170,170,170,42,127},doubleThird:Floating:ToBytes())
        VAR product := BasicArithmetic.Binary(BasicValue{1.5,'!'}, "*", BasicValue{1.25,'!'})
        Assert.Equal(<BYTE>{0,0,112,129},product:Floating:ToBytes())
        VAR cancelled := BasicArithmetic.Binary(product,"+",BasicValue{-1.875,'!'})
        Assert.Equal(<BYTE>{0,0,0,0},cancelled:Floating:ToBytes())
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
