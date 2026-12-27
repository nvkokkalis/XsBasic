USING System
USING System.Numerics
NAMESPACE XsBasic.Core

// The default transcendental path follows the single-precision routines in
// MATH1/MATH2. Coefficients are the original MBF bytes, not decimal literals.
INTERNAL STATIC CLASS BasicMath
    PRIVATE STATIC INITONLY _logP := Coefficients("9AF719832463438375CD8D84A97F8382") AS BasicMbf[]
    PRIVATE STATIC INITONLY _logQ := Coefficients("00000081E2B04D830A721183F404357F") AS BasicMbf[]
    PRIVATE STATIC INITONLY _exp := Coefficients("7C885974E0972677C41D1E7A5E50637C1AFE757E1872318000000081") AS BasicMbf[]
    PRIVATE STATIC INITONLY _sin := Coefficients("FBD71E866526998758342387E15DA586DB0F4983") AS BasicMbf[]
    PRIVATE STATIC INITONLY _atanReduce := Coefficients("D7B35D8100008081") AS BasicMbf[]
    PRIVATE STATIC INITONLY _atan := Coefficients("6235837E50244C7E79A9AA7F00000081") AS BasicMbf[]
    PRIVATE STATIC INITONLY _ln2 := Constant("18723180") AS BasicMbf
    PRIVATE STATIC INITONLY _log2e := Constant("3BAA3881") AS BasicMbf
    PRIVATE STATIC INITONLY _inverseTurn := Constant("0B444E6E83F9227E") AS BasicMbf
    PRIVATE STATIC INITONLY _tan15 := Constant("A230097F") AS BasicMbf
    PRIVATE STATIC INITONLY _piOverTwo := Constant("DB0F4981") AS BasicMbf
    PRIVATE STATIC INITONLY _piOverSix := Constant("920A0680") AS BasicMbf

    PRIVATE STATIC METHOD Constant(hexBytes AS STRING) AS BasicMbf
        RETURN BasicMbf.FromBytes(Convert.FromHexString(hexBytes))
    END METHOD

    PRIVATE STATIC METHOD Coefficients(hexBytes AS STRING) AS BasicMbf[]
        VAR coefficients := BasicMbf[]{hexBytes:Length/8}
        FOR VAR index := 0 UPTO coefficients:Length-1
            coefficients[index] := Constant(hexBytes:Substring(index*8,8))
        NEXT
        RETURN coefficients
    END METHOD

    PRIVATE STATIC METHOD SelectedPrecision(context AS BasicNumericContext?) AS INT
        RETURN IIF(context != NULL .AND. context:DoubleMath,56,24)
    END METHOD

    INTERNAL STATIC METHOD Evaluate(name AS STRING, value AS BasicValue, context AS BasicNumericContext?) AS BasicValue
        VAR argument := value:AsMbf(SelectedPrecision(context),context)
        LOCAL result AS BasicMbf
        IF name == "SQR"
            result := SquareRoot(argument,context)
        ELSEIF argument:Precision == 56
            result := BasicDoubleMath.Evaluate(name,argument,context)
        ELSE
            SWITCH name
            CASE "EXP"
                result := Exponential(argument,context)
            CASE "LOG"
                result := Logarithm(argument,context)
            CASE "SIN"
                result := Sine(argument,FALSE,context)
            CASE "COS"
                result := Sine(argument,TRUE,context)
            CASE "TAN"
                result := Sine(argument,FALSE,context):Divide(Sine(argument,TRUE,context),context)
            CASE "ATN"
                result := ArcTangent(argument,context)
            OTHERWISE
                THROW BasicRuntimeException{2}
            END SWITCH
        ENDIF
        RETURN BasicValue{result}
    END METHOD

    INTERNAL STATIC METHOD IntegerPart(value AS BasicMbf) AS BigInteger
        RETURN IIF(value:Scale >= 0,value:Mantissa << value:Scale,value:Mantissa/(BigInteger.One << -value:Scale))
    END METHOD

    PRIVATE STATIC METHOD AbsValue(value AS BasicMbf) AS BasicMbf
        RETURN IIF(value:Mantissa.Sign < 0,value:Negate(),value)
    END METHOD

    PRIVATE STATIC METHOD Scale(value AS BasicMbf, shift AS INT, context AS BasicNumericContext?) AS BasicMbf
        RETURN BasicMbf.FromRational(value:Mantissa,BigInteger.One,value:Scale+shift,value:Precision,context)
    END METHOD

    PRIVATE STATIC METHOD SquareRoot(value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        IF value:Mantissa.Sign < 0
            THROW BasicRuntimeException{5}
        ENDIF
        IF value:Mantissa.IsZero
            RETURN value
        ENDIF
        // MATH1 SQR forms one additional root bit, then rounds.
        VAR exponent := (INT)value:Mantissa.GetBitLength()-1+value:Scale
        VAR resultScale := (exponent >> 1)-(value:Precision-1)
        VAR radicand := value:Mantissa << (value:Scale-2*resultScale)
        VAR root := BigInteger.One << (((INT)radicand.GetBitLength()+1)/2)
        DO WHILE TRUE
            VAR candidate := (root+radicand/root) >> 1
            IF candidate >= root
                EXIT
            ENDIF
            root := candidate
        ENDDO
        VAR midpoint := 2*root+1
        IF 4*radicand >= midpoint*midpoint
            root++
        ENDIF
        RETURN BasicMbf.FromRational(root,BigInteger.One,resultScale,value:Precision,context)
    END METHOD

    PRIVATE STATIC METHOD Polynomial(value AS BasicMbf, coefficients AS BasicMbf[], context AS BasicNumericContext?) AS BasicMbf
        VAR result := coefficients[0]
        FOR VAR index := 1 UPTO coefficients:Length-1
            result := result:Multiply(value,context):Add(coefficients[index],context)
        NEXT
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD OddPolynomial(value AS BasicMbf, coefficients AS BasicMbf[], context AS BasicNumericContext?) AS BasicMbf
        RETURN Polynomial(value:Multiply(value,context),coefficients,context):Multiply(value,context)
    END METHOD

    PRIVATE STATIC METHOD Logarithm(value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        IF value:Mantissa.Sign <= 0
            THROW BasicRuntimeException{5}
        ENDIF
        IF value:CompareTo(BasicMbf.FromDouble(1,24)) == 0
            RETURN BasicMbf.FromDouble(0,24)
        ENDIF
        // MATH2 LOG normalizes X to [1/2,1) and evaluates Hart 2524.
        VAR exponent := value:Scale+24
        VAR normalized := BasicMbf.FromRational(value:Mantissa,BigInteger.One,-24,24)
        VAR numerator := Polynomial(normalized,_logP,context)
        VAR denominator := Polynomial(normalized,_logQ,context)
        VAR log2 := numerator:Divide(denominator,context):Add(BasicMbf.FromDouble(exponent,24),context)
        RETURN log2:Multiply(_ln2,context)
    END METHOD

    PRIVATE STATIC METHOD Exponential(value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        // MATH1 EXP computes 2^(X*LOG2(e)) with Hart 1302.
        VAR reduced := value:Multiply(_log2e,context)
        IF AbsValue(reduced):CompareTo(BasicMbf.FromDouble(128,24)) >= 0
            RETURN IIF(reduced:Mantissa.Sign < 0,BasicMbf.FromDouble(0,24),BasicMbf.Fault(6,1,24,context))
        ENDIF
        IF reduced:ToBytes()[3] < 104
            RETURN BasicMbf.FromDouble(1,24)
        ENDIF
        VAR whole := reduced:Integral(TRUE)
        VAR power := (INT)whole:AsDouble()
        IF power > 126
            RETURN BasicMbf.Fault(6,1,24,context)
        ENDIF
        VAR fraction := reduced:Add(whole:Negate(),context)
        RETURN Scale(Polynomial(fraction,_exp,context),power,context)
    END METHOD

    PRIVATE STATIC METHOD Fraction(value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        RETURN value:Add(value:Integral(TRUE):Negate(),context)
    END METHOD

    PRIVATE STATIC METHOD Sine(value AS BasicMbf, cosine AS LOGIC, context AS BasicNumericContext?) AS BasicMbf
        IF !cosine .AND. value:ToBytes()[3] < 119
            RETURN value
        ENDIF
        // SIN/COS RR reduces the single input using the double IN2PI table.
        VAR reduced := Fraction(AbsValue(value):ConvertPrecision(56):Multiply(_inverseTurn,context),context)
        IF cosine
            reduced := Fraction(reduced:Add(BasicMbf.FromDouble(.25,56),context),context)
        ENDIF
        reduced := Scale(reduced,2,context)
        VAR quadrant := (INT)reduced:Integral(TRUE):AsDouble()
        VAR fraction := Fraction(reduced,context)
        IF (quadrant & 1) != 0
            fraction := BasicMbf.FromDouble(1,56):Add(fraction:Negate(),context)
        ENDIF
        VAR angle := Scale(fraction,-2,context):ConvertPrecision(24,context)
        LOCAL result AS BasicMbf
        IF angle:ToBytes()[3] < 116
            result := angle:Multiply(_sin[_sin:Length-1],context)
        ELSE
            result := OddPolynomial(angle,_sin,context)
        ENDIF
        VAR negative := (quadrant >= 2) != (!cosine .AND. value:Mantissa.Sign < 0)
        RETURN IIF(negative,result:Negate(),result)
    END METHOD

    PRIVATE STATIC METHOD ArcTangent(value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        VAR reduced := AbsValue(value)
        VAR one := BasicMbf.FromDouble(1,24)
        VAR inverted := reduced:CompareTo(one) >= 0
        IF inverted
            reduced := one:Divide(reduced,context)
        ENDIF
        VAR shifted := reduced:CompareTo(_tan15) >= 0
        IF shifted
            VAR denominator := reduced:Add(_atanReduce[0],context)
            reduced := Polynomial(reduced,_atanReduce,context):Divide(denominator,context)
        ENDIF
        VAR result := OddPolynomial(reduced,_atan,context)
        IF shifted
            result := result:Add(_piOverSix,context)
        ENDIF
        IF inverted
            result := _piOverTwo:Add(result:Negate(),context)
        ENDIF
        RETURN IIF(value:Mantissa.Sign < 0,result:Negate(),result)
    END METHOD

    INTERNAL STATIC METHOD Power(first AS BasicValue, second AS BasicValue, context AS BasicNumericContext?) AS BasicValue
        VAR precision := SelectedPrecision(context)
        VAR factor := first:AsMbf(precision,context)
        VAR exponent := second:AsMbf(precision,context)
        context?:BeginLimitedWarnings()
        TRY
            RETURN BasicValue{PowerValue(factor,exponent,context)}
        FINALLY
            context?:EndLimitedWarnings()
        END TRY
    END METHOD

    PRIVATE STATIC METHOD PowerValue(factor AS BasicMbf, exponent AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        VAR precision := factor:Precision
        VAR one := BasicMbf.FromDouble(1,precision)
        IF exponent:Mantissa.IsZero
            RETURN one
        ENDIF
        VAR inverse := exponent:Mantissa.Sign < 0
        IF factor:Mantissa.IsZero
            RETURN IIF(inverse,BasicMbf.Fault(11,1,precision,context),factor)
        ENDIF
        exponent := AbsValue(exponent)
        VAR integral := exponent:Integral(FALSE)
        VAR whole := integral:CompareTo(exponent) == 0
        VAR integer := IntegerPart(integral)
        VAR negativeFactor := factor:Mantissa.Sign < 0
        IF negativeFactor .AND. (!whole .OR. integer >= (BigInteger.One << precision))
            THROW BasicRuntimeException{5}
        ENDIF
        VAR negativeResult := negativeFactor .AND. !integer.IsEven
        LOCAL result AS BasicMbf
        IF whole .AND. integer < 32768
            // MATH1 XTON squares the factor and multiplies selected powers.
            VAR count := (INT)integer
            result := one
            DO WHILE count > 0
                IF (count & 1) != 0
                    result := result:Multiply(factor,context)
                ENDIF
                count := count >> 1
                IF count > 0
                    factor := factor:Multiply(factor,context)
                ENDIF
            ENDDO
        ELSE
            VAR absolute := AbsValue(factor)
            IF precision == 24
                result := Exponential(Logarithm(absolute,context):Multiply(exponent,context),context)
            ELSE
                VAR logarithm := BasicDoubleMath.Evaluate("LOG",absolute,context)
                result := BasicDoubleMath.Evaluate("EXP",logarithm:Multiply(exponent,context),context)
            ENDIF
            IF negativeResult
                result := result:Negate()
            ENDIF
        ENDIF
        IF inverse
            IF result:Mantissa.IsZero
                RETURN BasicMbf.Fault(6,IIF(negativeResult,-1,1),precision,context)
            ENDIF
            result := one:Divide(result,context)
        ENDIF
        RETURN result
    END METHOD
END CLASS
