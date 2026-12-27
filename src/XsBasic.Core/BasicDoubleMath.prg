USING System
USING System.Numerics
NAMESPACE XsBasic.Core

// The optional /D mode works in binary fixed point with sufficient guard
// bits to reduce even the largest MBF angles. The released 1983 source
// lacks the double transcendental implementation. These routines return
// mathematical 56-bit MBF results using deterministic series arithmetic.
INTERNAL STATIC CLASS BasicDoubleMath
    PRIVATE CONST FractionalBits := 256 AS INT
    PRIVATE STATIC INITONLY _unit := BigInteger.One << FractionalBits AS BigInteger
    PRIVATE STATIC INITONLY _pi := 16*AtanSeries(_unit/5)-4*AtanSeries(_unit/239) AS BigInteger
    PRIVATE STATIC INITONLY _ln2 := LogSeries(_unit/3) AS BigInteger

    INTERNAL STATIC METHOD Evaluate(name AS STRING, value AS BasicMbf, context AS BasicNumericContext?) AS BasicMbf
        VAR argument := FixedPoint(value)
        SWITCH name
        CASE "EXP"
            RETURN Exponential(argument,context)
        CASE "LOG"
            IF value:Mantissa.Sign <= 0
                THROW BasicRuntimeException{5}
            ENDIF
            VAR exponent := value:Scale+55
            VAR normalized := value:Mantissa << (FractionalBits-55)
            VAR ratio := Divide(normalized-_unit,normalized+_unit)
            RETURN Result(LogSeries(ratio)+exponent*_ln2,context)
        CASE "SIN"
        CASE "COS"
        CASE "TAN"
            VAR angle := ReduceAngle(argument)
            IF name == "SIN"
                RETURN Result(Sine(angle),context)
            ELSEIF name == "COS"
                RETURN Result(Cosine(angle),context)
            ENDIF
            RETURN BasicMbf.FromRational(Sine(angle),Cosine(angle),0,56,context)
        CASE "ATN"
            RETURN Result(ArcTangent(argument),context)
        END SWITCH
        THROW BasicRuntimeException{2}
    END METHOD

    PRIVATE STATIC METHOD FixedPoint(value AS BasicMbf) AS BigInteger
        RETURN value:Mantissa << (value:Scale+FractionalBits)
    END METHOD

    PRIVATE STATIC METHOD Result(value AS BigInteger, context AS BasicNumericContext?) AS BasicMbf
        RETURN BasicMbf.FromRational(value,BigInteger.One,-FractionalBits,56,context)
    END METHOD

    PRIVATE STATIC METHOD Multiply(first AS BigInteger, second AS BigInteger) AS BigInteger
        RETURN first*second/_unit
    END METHOD

    PRIVATE STATIC METHOD Divide(first AS BigInteger, second AS BigInteger) AS BigInteger
        RETURN (first << FractionalBits)/second
    END METHOD

    PRIVATE STATIC METHOD Exponential(argument AS BigInteger, context AS BasicNumericContext?) AS BasicMbf
        VAR power := BigInteger.DivRem(argument,_ln2,OUT VAR remainder)
        IF remainder.Sign < 0
            power--
            remainder += _ln2
        ENDIF
        IF power > 126
            RETURN BasicMbf.Fault(6,1,56,context)
        ENDIF
        IF power < -128
            RETURN BasicMbf.FromDouble(0,56)
        ENDIF
        VAR sum := _unit
        VAR term := _unit
        VAR divisor := 1
        DO WHILE TRUE
            term := Multiply(term,remainder)/divisor
            IF term.IsZero
                EXIT
            ENDIF
            sum += term
            divisor++
        ENDDO
        RETURN BasicMbf.FromRational(sum,BigInteger.One,(INT)power-FractionalBits,56,context)
    END METHOD

    // log(m) = 2*atanh((m-1)/(m+1)); |ratio| <= 1/3.
    PRIVATE STATIC METHOD LogSeries(ratio AS BigInteger) AS BigInteger
        VAR squared := Multiply(ratio,ratio)
        VAR power := ratio
        VAR sum := ratio
        VAR divisor := 3
        DO WHILE TRUE
            power := Multiply(power,squared)
            VAR term := power/divisor
            IF term.IsZero
                EXIT
            ENDIF
            sum += term
            divisor += 2
        ENDDO
        RETURN 2*sum
    END METHOD

    PRIVATE STATIC METHOD ReduceAngle(angle AS BigInteger) AS BigInteger
        VAR turn := 2*_pi
        angle %= turn
        IF angle > _pi
            angle -= turn
        ELSEIF angle < -_pi
            angle += turn
        ENDIF
        RETURN angle
    END METHOD

    PRIVATE STATIC METHOD Sine(angle AS BigInteger) AS BigInteger
        VAR squared := -Multiply(angle,angle)
        VAR sum := angle
        VAR term := angle
        VAR degree := 2
        DO WHILE TRUE
            term := Multiply(term,squared)/(degree*(degree+1))
            IF term.IsZero
                EXIT
            ENDIF
            sum += term
            degree += 2
        ENDDO
        RETURN sum
    END METHOD

    PRIVATE STATIC METHOD Cosine(angle AS BigInteger) AS BigInteger
        VAR squared := -Multiply(angle,angle)
        VAR sum := _unit
        VAR term := _unit
        VAR degree := 1
        DO WHILE TRUE
            term := Multiply(term,squared)/(degree*(degree+1))
            IF term.IsZero
                EXIT
            ENDIF
            sum += term
            degree += 2
        ENDDO
        RETURN sum
    END METHOD

    PRIVATE STATIC METHOD ArcTangent(argument AS BigInteger) AS BigInteger
        VAR negative := argument.Sign < 0
        argument := BigInteger.Abs(argument)
        VAR inverted := argument > _unit
        IF inverted
            argument := Divide(_unit,argument)
        ENDIF
        VAR shifted := argument > _unit/2
        IF shifted
            argument := Divide(argument-_unit,argument+_unit)
        ENDIF
        VAR result := AtanSeries(argument)
        IF shifted
            result += _pi/4
        ENDIF
        IF inverted
            result := _pi/2-result
        ENDIF
        RETURN IIF(negative,-result,result)
    END METHOD

    PRIVATE STATIC METHOD AtanSeries(argument AS BigInteger) AS BigInteger
        VAR squared := -Multiply(argument,argument)
        VAR power := argument
        VAR sum := argument
        VAR divisor := 3
        DO WHILE TRUE
            power := Multiply(power,squared)
            VAR term := power/divisor
            IF term.IsZero
                EXIT
            ENDIF
            sum += term
            divisor += 2
        ENDDO
        RETURN sum
    END METHOD
END CLASS
