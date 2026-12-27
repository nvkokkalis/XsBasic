USING System
USING System.Globalization
USING System.Numerics
NAMESPACE XsBasic.Core

// FOTNV brackets the printable significand in the original floating type.
// FOTCV then rounds by adding .5 to a nonintegral value before truncating.
// PUF and PUFE shift with the MBF reciprocal of ten before that rounding.
INTERNAL STATIC CLASS BasicDecimalOutput
    // MATH1 FOTB, indexed by the stored binary exponent.
    PRIVATE STATIC INITONLY _brackets := <INT>{;
        38,38,38,38,38,38,38,38,;
        38,38,38,38,38,38,38,38,;
        38,38,38,38,38,38,38,38,;
        38,37,37,37,36,36,36,35,;
        35,35,34,34,34,34,33,33,;
        33,32,32,32,31,31,31,31,;
        30,30,30,29,29,29,29,28,;
        28,28,27,27,27,26,26,26,;
        25,25,25,25,24,24,24,23,;
        23,23,23,22,22,22,22,21,;
        21,21,20,20,20,19,19,19,;
        19,18,18,18,17,17,17,16,;
        16,16,16,15,15,15,14,14,;
        14,13,13,13,13,12,12,12,;
        11,11,11,10,10,10,10,9,;
        9,9,8,8,8,7,7,7,;
        6,6,6,6,5,5,5,4,;
        4,4,3,3,3,3,2,2,;
        2,1,1,1,0,0,0,0,;
        -1,-1,-1,-2,-2,-2,-3,-3,;
        -3,-3,-4,-4,-4,-5,-5,-5,;
        -6,-6,-6,-6,-7,-7,-7,-8,;
        -8,-8,-9,-9,-9,-9,-10,-10,;
        -10,-11,-11,-11,-12,-12,-12,-12,;
        -13,-13,-13,-14,-14,-14,-15,-15,;
        -15,-15,-16,-16,-16,-17,-17,-17,;
        -18,-18,-18,-18,-19,-19,-19,-20,;
        -20,-20,-21,-21,-21,-21,-22,-22,;
        -22,-23,-23,-23,-24,-24,-24,-25,;
        -25,-25,-25,-26,-26,-26,-27,-27,;
        -27,-28,-28,-28,-28,-29,-29,-29,;
        -30,-30,-30,-31,-31,-31,-31,-32} AS INT[]
    PRIVATE STATIC INITONLY _tenth := BasicMbf.FromBytes(Convert.FromHexString("CDCCCCCCCCCC4C7D")) AS BasicMbf
    PRIVATE STATIC INITONLY _largestDoubleDigits := BasicMbf.FromBytes(Convert.FromHexString("FDFF03BFC91B0EB6")) AS BasicMbf

    PRIVATE STATIC METHOD Bracket(value AS BasicMbf, complement OUT INT) AS BasicMbf
        complement := 0
        VAR magnitude := IIF(value:Mantissa.Sign < 0,value:Negate(),value)
        IF magnitude:Mantissa.IsZero
            RETURN magnitude
        ENDIF
        VAR precision := magnitude:Precision
        DO WHILE TRUE
            VAR shift := _brackets[magnitude:ToBytes()[precision/8]]
            IF shift == 0
                EXIT
            ENDIF
            VAR expanded := magnitude:ConvertPrecision(56)
            IF shift < 0
                expanded := expanded:Divide(BasicNumericInput.PowerOfTen(-shift))
            ELSE
                expanded := expanded:Multiply(BasicNumericInput.PowerOfTen(shift))
            ENDIF
            magnitude := expanded:ConvertPrecision(precision)
            complement -= shift
        ENDDO
        IF magnitude:CompareTo(BasicMbf.FromDouble(1000000,precision)) < 0
            magnitude := magnitude:Multiply(BasicMbf.FromDouble(10,precision))
            complement--
        ENDIF
        IF precision == 56
            magnitude := magnitude:Multiply(BasicNumericInput.PowerOfTen(9))
            complement -= 9
            IF magnitude:CompareTo(_largestDoubleDigits) > 0
                magnitude := magnitude:Multiply(_tenth)
                complement++
            ENDIF
        ENDIF
        RETURN magnitude
    END METHOD

    PRIVATE STATIC METHOD Extract(value AS BasicMbf) AS BigInteger
        VAR whole := value:TruncatedInteger()
        IF value:CompareTo(BasicMbf.FromRational(whole,BigInteger.One,0,value:Precision)) != 0
            RETURN value:Add(BasicMbf.FromDouble(.5,value:Precision)):TruncatedInteger()
        ENDIF
        RETURN whole
    END METHOD

    PRIVATE STATIC METHOD RoundDigits(value AS BasicMbf, shift AS INT) AS BigInteger
        IF shift >= 0
            RETURN Extract(value)*BigInteger.Pow(10,shift)
        ENDIF
        VAR tenth := _tenth:ConvertPrecision(value:Precision)
        FOR VAR index := 1 UPTO -shift
            value := value:Multiply(tenth)
            IF value:Mantissa.IsZero
                RETURN BigInteger.Zero
            ENDIF
        NEXT
        RETURN Extract(value)
    END METHOD

    INTERNAL STATIC METHOD FixedMagnitude(value AS BasicMbf, places AS INT) AS BigInteger
        VAR bracketed := Bracket(value,OUT VAR complement)
        RETURN RoundDigits(bracketed,complement+places)
    END METHOD

    INTERNAL STATIC METHOD ScientificMagnitude(value AS BasicMbf, integerPlaces AS INT, fractionPlaces AS INT, exponent OUT INT) AS BigInteger
        exponent := 0
        IF value:Mantissa.IsZero
            RETURN BigInteger.Zero
        ENDIF
        VAR budget := IIF(value:Precision == 24,7,16)
        VAR bracketed := Bracket(value,OUT VAR complement)
        exponent := complement+budget-integerPlaces
        VAR requested := Math.Max(1,integerPlaces+fractionPlaces)
        VAR magnitude := RoundDigits(bracketed,requested-budget)
        IF magnitude >= BigInteger.Pow(10,requested)
            magnitude /= 10
            exponent++
        ENDIF
        RETURN magnitude
    END METHOD

    INTERNAL STATIC METHOD General(value AS BasicMbf) AS STRING
        IF value:Mantissa.IsZero
            RETURN "0"
        ENDIF
        VAR bracketed := Bracket(value,OUT VAR complement)
        VAR rounded := Extract(bracketed)
        VAR digits := rounded:ToString(CultureInfo.InvariantCulture)
        VAR exponent := complement+digits:Length-1
        digits := digits:TrimEnd('0')
        VAR budget := IIF(value:Precision == 24,7,16)
        VAR sign := IIF(value:Mantissa.Sign < 0,"-","")
        IF exponent >= budget .OR. (exponent < 0 .AND. digits:Length-1-exponent > budget)
            VAR mantissaText := digits:Substring(0,1)
            IF digits:Length > 1
                mantissaText += "."+digits:Substring(1)
            ENDIF
            RETURN sign+mantissaText+IIF(value:Precision == 24,"E","D")+IIF(exponent < 0,"-","+")+Math.Abs(exponent):ToString("00",CultureInfo.InvariantCulture)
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
END CLASS
