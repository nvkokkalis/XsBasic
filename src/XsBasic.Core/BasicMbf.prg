USING System
USING System.Globalization
USING System.Numerics
NAMESPACE XsBasic.Core

// MBF stores a normalized signed mantissa and an eight-bit exponent.
// The exact value is Mantissa * 2^Scale. Precision includes the implicit bit.
PUBLIC SEALED CLASS BasicMbf
    PUBLIC PROPERTY Mantissa AS BigInteger AUTO GET
    PUBLIC PROPERTY Scale AS INT AUTO GET
    PUBLIC PROPERTY Precision AS INT AUTO GET
    PRIVATE INITONLY _zeroEncoding AS BYTE[]

    PRIVATE CONSTRUCTOR(mantissa AS BigInteger, scale AS INT, precision AS INT, zeroEncoding := NULL AS BYTE[])
        SELF:Mantissa := mantissa
        SELF:Scale := scale
        SELF:Precision := precision
        _zeroEncoding := zeroEncoding
    END CONSTRUCTOR

    PUBLIC STATIC METHOD FromRational(numerator AS BigInteger, denominator AS BigInteger, scale AS INT, precision AS INT) AS BasicMbf
        RETURN FromRational(numerator,denominator,scale,precision,NULL)
    END METHOD

    INTERNAL STATIC METHOD FromRational(numerator AS BigInteger, denominator AS BigInteger, scale AS INT, precision AS INT, context AS BasicNumericContext?) AS BasicMbf
        IF denominator.IsZero
            RETURN Fault(11,numerator.Sign,precision,context)
        ENDIF
        IF numerator.IsZero
            RETURN BasicMbf{BigInteger.Zero,0,precision}
        ENDIF
        VAR sign := numerator.Sign*denominator.Sign
        VAR top := BigInteger.Abs(numerator)
        VAR bottom := BigInteger.Abs(denominator)
        VAR power := (INT)(top.GetBitLength()-bottom.GetBitLength())
        IF power >= 0
            IF top < (bottom << power)
                power--
            ENDIF
        ELSEIF (top << -power) < bottom
            power--
        ENDIF
        VAR exponent := power+scale
        IF exponent < -128
            RETURN BasicMbf{BigInteger.Zero,0,precision}
        ENDIF
        IF exponent > 126
            RETURN Fault(6,sign,precision,context)
        ENDIF
        VAR shift := precision-1-power
        IF shift >= 0
            top := top << shift
        ELSE
            bottom := bottom << -shift
        ENDIF
        VAR rounded := BigInteger.DivRem(top,bottom,OUT VAR remainder)
        VAR twice := remainder*2
        // MATH2.ASM $ROUND/$ROUNS: round halfway cases to even.
        IF twice > bottom .OR. (twice == bottom .AND. !rounded.IsEven)
            rounded++
        ENDIF
        IF rounded >= (BigInteger.One << precision)
            rounded := rounded >> 1
            exponent++
            IF exponent > 126
                RETURN Fault(6,sign,precision,context)
            ENDIF
        ENDIF
        RETURN BasicMbf{rounded*sign,exponent-(precision-1),precision}
    END METHOD

    INTERNAL STATIC METHOD Fault(code AS INT, sign AS INT, precision AS INT, context AS BasicNumericContext?) AS BasicMbf
        IF context == NULL
            THROW BasicRuntimeException{code}
        ENDIF
        RETURN context:Recover(code,sign,precision)
    END METHOD

    INTERNAL STATIC METHOD Maximum(sign AS INT, precision AS INT) AS BasicMbf
        RETURN BasicMbf{((BigInteger.One << precision)-1)*IIF(sign < 0,-1,1),127-precision,precision}
    END METHOD

    PUBLIC STATIC METHOD FromDouble(value AS REAL8, precision AS INT) AS BasicMbf
        IF !Double.IsFinite(value)
            THROW BasicRuntimeException{"Overflow"}
        ENDIF
        IF value == 0
            RETURN BasicMbf{BigInteger.Zero,0,precision}
        ENDIF
        VAR exponent := Math.ILogB(Math.Abs(value))
        VAR integerMantissa := BigInteger{Math.ScaleB(value,52-exponent)}
        RETURN FromRational(integerMantissa,BigInteger.One,exponent-52,precision)
    END METHOD

    PUBLIC STATIC METHOD FromDecimal(source AS STRING, precision AS INT) AS BasicMbf
        VAR text := source:ToUpperInvariant():Replace('D','E')
        LOCAL exponent := 0 AS INT
        VAR marker := text:IndexOf('E')
        IF marker >= 0
            VAR exponentText := text:Substring(marker+1)
            IF exponentText != "" .AND. exponentText != "+" .AND. exponentText != "-" .AND. !Int32.TryParse(exponentText,NumberStyles.Integer,CultureInfo.InvariantCulture,OUT exponent)
                THROW BasicRuntimeException{"Syntax error"}
            ENDIF
            text := text:Substring(0,marker)
        ENDIF
        VAR dot := text:IndexOf('.')
        IF dot >= 0
            exponent -= text:Length-dot-1
            text := text:Remove(dot,1)
        ENDIF
        IF text == "" .OR. text == "+" .OR. text == "-"
            text := "0"
        ENDIF
        IF !BigInteger.TryParse(text,NumberStyles.Integer,CultureInfo.InvariantCulture,OUT VAR mantissa)
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        IF mantissa.IsZero .OR. exponent < -1000
            RETURN BasicMbf{BigInteger.Zero,0,precision}
        ENDIF
        IF exponent > 1000
            THROW BasicRuntimeException{"Overflow"}
        ENDIF
        IF exponent >= 0
            RETURN FromRational(mantissa*BigInteger.Pow(10,exponent),BigInteger.One,0,precision)
        ENDIF
        RETURN FromRational(mantissa,BigInteger.Pow(10,-exponent),0,precision)
    END METHOD

    PUBLIC STATIC METHOD FromBytes(bytes AS BYTE[]) AS BasicMbf
        IF bytes:Length != 4 .AND. bytes:Length != 8
            THROW ArgumentException{"MBF requires four or eight bytes"}
        ENDIF
        VAR precision := (bytes:Length-1)*8
        VAR exponent := (INT)bytes[bytes:Length-1]
        IF exponent == 0
            // An exponent of zero is numerically zero, irrespective of the
            // other bytes. GET, CVx and variable copies must preserve them.
            RETURN BasicMbf{BigInteger.Zero,0,precision,(BYTE[])bytes:Clone()}
        ENDIF
        LOCAL fraction := BigInteger.Zero AS BigInteger
        FOR VAR index := bytes:Length-2 DOWNTO 0
            VAR part := (INT)bytes[index]
            IF index == bytes:Length-2
                part := part & 127
            ENDIF
            fraction := (fraction << 8)+part
        NEXT
        VAR sign := IIF((bytes[bytes:Length-2] & 128) != 0,-1,1)
        VAR mantissa := (fraction+(BigInteger.One << (precision-1)))*sign
        RETURN BasicMbf{mantissa,exponent-128-precision,precision}
    END METHOD

    PUBLIC METHOD ToBytes() AS BYTE[]
        VAR bytes := BYTE[]{Precision/8+1}
        IF Mantissa.IsZero
            RETURN IIF(_zeroEncoding == NULL,bytes,(BYTE[])_zeroEncoding:Clone())
        ENDIF
        VAR fraction := BigInteger.Abs(Mantissa)-(BigInteger.One << (Precision-1))
        FOR VAR index := 0 UPTO bytes:Length-2
            bytes[index] := (BYTE)(fraction & 255)
            fraction := fraction >> 8
        NEXT
        IF Mantissa.Sign < 0
            bytes[bytes:Length-2] := (BYTE)(bytes[bytes:Length-2] | 128)
        ENDIF
        bytes[bytes:Length-1] := (BYTE)(Scale+Precision+128)
        RETURN bytes
    END METHOD

    PUBLIC METHOD AsDouble() AS REAL8
        RETURN Math.ScaleB((REAL8)Mantissa,Scale)
    END METHOD

    PUBLIC METHOD ConvertPrecision(precision AS INT) AS BasicMbf
        RETURN ConvertPrecision(precision,NULL)
    END METHOD

    INTERNAL METHOD ConvertPrecision(precision AS INT, context AS BasicNumericContext?) AS BasicMbf
        IF precision == SELF:Precision
            RETURN SELF
        ENDIF
        RETURN FromRational(Mantissa,BigInteger.One,Scale,precision,context)
    END METHOD

    PUBLIC METHOD Negate() AS BasicMbf
        RETURN BasicMbf{-Mantissa,Scale,Precision}
    END METHOD

    PUBLIC METHOD RoundInteger() AS INT
        VAR magnitude := RoundedInteger()
        IF magnitude < -32768 .OR. magnitude > 32767
            THROW BasicRuntimeException{6}
        ENDIF
        RETURN (INT)magnitude
    END METHOD

    INTERNAL METHOD RoundWord() AS INT
        VAR magnitude := RoundedInteger()
        IF magnitude < -32768 .OR. magnitude > 65535
            THROW BasicRuntimeException{6}
        ENDIF
        RETURN (INT)magnitude & 65535
    END METHOD

    PRIVATE METHOD RoundedInteger() AS BigInteger
        VAR magnitude := BigInteger.Abs(Mantissa)
        IF Scale >= 0
            magnitude := magnitude << Scale
        ELSE
            VAR denominator := BigInteger.One << -Scale
            magnitude := BigInteger.DivRem(magnitude,denominator,OUT VAR remainder)
            IF remainder*2 >= denominator
                magnitude++
            ENDIF
        ENDIF
        RETURN magnitude*Mantissa.Sign
    END METHOD

    PUBLIC METHOD Integral(floorValue AS LOGIC) AS BasicMbf
        IF Scale >= 0
            RETURN SELF
        ENDIF
        VAR denominator := BigInteger.One << -Scale
        VAR whole := BigInteger.DivRem(Mantissa,denominator,OUT VAR remainder)
        IF floorValue .AND. Mantissa.Sign < 0 .AND. !remainder.IsZero
            whole--
        ENDIF
        RETURN FromRational(whole,BigInteger.One,0,Precision)
    END METHOD

    // Free-format output follows the seven/sixteen digit budget of
    // MATH1.ASM FOFMT. Use the exact mantissa for decimal extraction.
    PUBLIC METHOD FormatGeneral() AS STRING
        IF Mantissa.IsZero
            RETURN "0"
        ENDIF
        VAR exponent := DecimalExponent()
        VAR digitBudget := IIF(Precision == 24,7,16)
        VAR rounded := RoundedDecimalMagnitude(digitBudget-1-exponent)
        IF rounded >= BigInteger.Pow(10,digitBudget)
            rounded /= 10
            exponent++
        ENDIF
        VAR digits := rounded:ToString(CultureInfo.InvariantCulture):TrimEnd('0')
        VAR sign := IIF(Mantissa.Sign < 0,"-","")
        IF exponent >= digitBudget .OR. (exponent < 0 .AND. digits:Length-1-exponent > digitBudget)
            VAR mantissaText := digits:Substring(0,1)
            IF digits:Length > 1
                mantissaText += "."+digits:Substring(1)
            ENDIF
            RETURN sign+mantissaText+IIF(Precision == 24,"E","D")+IIF(exponent < 0,"-","+")+Math.Abs(exponent):ToString("00",CultureInfo.InvariantCulture)
        ENDIF
        VAR decimalPoint := exponent+1
        IF decimalPoint <= 0
            RETURN sign+"."+String{'0',-decimalPoint}+digits
        ENDIF
        IF decimalPoint >= digits:Length
            RETURN sign+digits+String{'0',decimalPoint-digits:Length}
        ENDIF
        RETURN sign+digits:Substring(0,decimalPoint)+"."+digits:Substring(decimalPoint)
    END METHOD

    PRIVATE METHOD Magnitude(numerator OUT BigInteger, denominator OUT BigInteger) AS VOID
        numerator := BigInteger.Abs(Mantissa)
        denominator := BigInteger.One
        IF Scale >= 0
            numerator := numerator << Scale
        ELSE
            denominator := denominator << -Scale
        ENDIF
    END METHOD

    INTERNAL METHOD DecimalExponent() AS INT
        IF Mantissa.IsZero
            RETURN 0
        ENDIF
        Magnitude(OUT VAR numerator,OUT VAR denominator)
        VAR exponent := (INT)Math.Floor(Math.Log10(Math.Abs(AsDouble())))
        DO WHILE ComparePowerOfTen(numerator,denominator,exponent) < 0
            exponent--
        ENDDO
        DO WHILE ComparePowerOfTen(numerator,denominator,exponent+1) >= 0
            exponent++
        ENDDO
        RETURN exponent
    END METHOD

    // Decimal formatting in MATH1/MATH2 rounds magnitudes at a decimal
    // position before inserting punctuation, signs and padding.
    INTERNAL METHOD RoundedDecimalMagnitude(places AS INT) AS BigInteger
        Magnitude(OUT VAR numerator,OUT VAR denominator)
        IF places >= 0
            numerator *= BigInteger.Pow(10,places)
        ELSE
            denominator *= BigInteger.Pow(10,-places)
        ENDIF
        VAR rounded := BigInteger.DivRem(numerator,denominator,OUT VAR remainder)
        IF remainder*2 >= denominator
            rounded++
        ENDIF
        RETURN rounded
    END METHOD

    PRIVATE STATIC METHOD ComparePowerOfTen(numerator AS BigInteger, denominator AS BigInteger, power AS INT) AS INT
        IF power >= 0
            RETURN numerator.CompareTo(denominator*BigInteger.Pow(10,power))
        ENDIF
        RETURN (numerator*BigInteger.Pow(10,-power)).CompareTo(denominator)
    END METHOD
    PUBLIC METHOD CompareTo(other AS BasicMbf) AS INT
        VAR common := Math.Min(Scale,other:Scale)
        RETURN (Mantissa << (Scale-common)).CompareTo(other:Mantissa << (other:Scale-common))
    END METHOD

    PUBLIC METHOD Add(other AS BasicMbf) AS BasicMbf
        RETURN Add(other,NULL)
    END METHOD

    INTERNAL METHOD Add(other AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        VAR common := Math.Min(Scale,other:Scale)
        VAR sum := (Mantissa << (Scale-common))+(other:Mantissa << (other:Scale-common))
        RETURN FromRational(sum,BigInteger.One,common,Precision,context)
    END METHOD

    PUBLIC METHOD Multiply(other AS BasicMbf) AS BasicMbf
        RETURN Multiply(other,NULL)
    END METHOD

    INTERNAL METHOD Multiply(other AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        RETURN FromRational(Mantissa*other:Mantissa,BigInteger.One,Scale+other:Scale,Precision,context)
    END METHOD

    PUBLIC METHOD Divide(other AS BasicMbf) AS BasicMbf
        RETURN Divide(other,NULL)
    END METHOD

    INTERNAL METHOD Divide(other AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        RETURN FromRational(Mantissa,other:Mantissa,Scale-other:Scale,Precision,context)
    END METHOD
END CLASS
