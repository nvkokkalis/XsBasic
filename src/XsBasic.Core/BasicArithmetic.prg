USING System
NAMESPACE XsBasic.Core

// BASIC-specific conversions and operators. Core floating operations use MBF.
PUBLIC STATIC CLASS BasicArithmetic
    PUBLIC STATIC METHOD IntegerValue(n AS REAL8) AS INT
        VAR rounded := Math.Round(n,MidpointRounding.AwayFromZero)
        IF !Double.IsFinite(rounded) .OR. rounded < -32768 .OR. rounded > 32767
            THROW BasicRuntimeException{"Overflow"}
        ENDIF
        RETURN (INT)rounded
    END METHOD

    PUBLIC STATIC METHOD IntegerValue(value AS BasicValue) AS INT
        IF value:Floating != NULL
            RETURN value:Floating:RoundInteger()
        ENDIF
        RETURN IntegerValue(value:Numeric())
    END METHOD

    INTERNAL STATIC METHOD WordValue(value AS BasicValue) AS INT
        IF value:Floating != NULL
            RETURN value:Floating:RoundWord()
        ENDIF
        VAR rounded := Math.Round(value:Numeric(),MidpointRounding.AwayFromZero)
        IF !Double.IsFinite(rounded) .OR. rounded < -32768 .OR. rounded > 65535
            THROW BasicRuntimeException{6}
        ENDIF
        RETURN (INT)rounded & 65535
    END METHOD

    PUBLIC STATIC METHOD NumberValue(n AS REAL8, kind AS CHAR) AS BasicValue
        IF kind == '%'
            RETURN BasicValue{IntegerValue(n),kind}
        ENDIF
        RETURN BasicValue{n,kind}
    END METHOD

    PUBLIC STATIC METHOD NumberValue(value AS BasicValue, kind AS CHAR) AS BasicValue
        RETURN NumberValue(value,kind,NULL)
    END METHOD

    INTERNAL STATIC METHOD NumberValue(value AS BasicValue, kind AS CHAR, context AS BasicNumericContext?) AS BasicValue
        IF kind == '%'
            RETURN BasicValue{IntegerValue(value),kind}
        ENDIF
        RETURN BasicValue{value:AsMbf(IIF(kind == '!',24,56),context)}
    END METHOD

    PUBLIC STATIC METHOD ParseLiteral(text AS STRING) AS BasicValue
        RETURN BasicNumericInput.Parse(text,FALSE,NULL)
    END METHOD

    INTERNAL STATIC METHOD ParseLiteral(text AS STRING, context AS BasicNumericContext?) AS BasicValue
        RETURN BasicNumericInput.Parse(text,FALSE,context)
    END METHOD

    PUBLIC STATIC METHOD Unary(op AS STRING, value AS BasicValue) AS BasicValue
        // EVAL skips unary plus and VNEG leaves string values unchanged.
        IF op == "+" .OR. (op == "-" .AND. value:Kind == '$')
            RETURN value
        ENDIF
        VAR n := value:Numeric()
        IF op == "NOT"
            RETURN BasicValue{~IntegerValue(value),'%'}
        ENDIF
        IF value:Floating != NULL
            RETURN BasicValue{value:Floating:Negate()}
        ENDIF
        RETURN NumberValue(-n,IIF(n == -32768,'!','%'))
    END METHOD

    INTERNAL STATIC METHOD PrepareLeftOperand(value AS BasicValue, op AS STRING, context AS BasicNumericContext) AS BasicValue
        // GWEVAL ANDORD/EXPSTK/NUMREL save the converted left operand
        // before LPOPER evaluates the right operand.
        SWITCH op
        CASE "\"
        CASE "MOD"
        CASE "AND"
        CASE "OR"
        CASE "XOR"
        CASE "EQV"
        CASE "IMP"
            RETURN NumberValue(value,'%')
        CASE "^"
            RETURN BasicValue{value:AsMbf(BasicMath.SelectedPrecision(context),context)}
        CASE "-"
        CASE "*"
        CASE "/"
            value:Numeric()
        END SWITCH
        RETURN value
    END METHOD

    PUBLIC STATIC METHOD Binary(a AS BasicValue, op AS STRING, b AS BasicValue) AS BasicValue
        RETURN Binary(a,op,b,NULL)
    END METHOD

    INTERNAL STATIC METHOD Binary(a AS BasicValue, op AS STRING, b AS BasicValue, context AS BasicNumericContext?, codePage := NULL AS BasicCodePage?) AS BasicValue
        IF a:Kind == '$' .AND. b:Kind == '$'
            IF op == "+"
                IF a:Text:Length+b:Text:Length > 255
                    THROW BasicRuntimeException{"String too long"}
                ENDIF
                RETURN BasicValue{a:Text+b:Text}
            ENDIF
            RETURN BasicValue{IIF(Compare((codePage ?? BasicCodePage.Default):Compare(a:Text,b:Text),op),-1,0),'%'}
        ENDIF
        VAR x := a:Numeric()
        VAR y := b:Numeric()
        VAR kind := IIF(a:Kind == '#' .OR. b:Kind == '#','#',IIF(a:Kind == '%' .AND. b:Kind == '%','%','!'))
        VAR precision := IIF(kind == '#',56,24)
        SWITCH op
        CASE "+"
        CASE "-"
        CASE "*"
            IF kind != '%'
                VAR first := a:AsMbf(precision,context)
                VAR second := b:AsMbf(precision,context)
                IF op == "+"
                    RETURN BasicValue{first:Add(second,context)}
                ELSEIF op == "-"
                    RETURN BasicValue{first:Add(second:Negate(),context)}
                ENDIF
                RETURN BasicValue{first:Multiply(second,context)}
            ENDIF
            VAR left := (INT)x
            VAR right := (INT)y
            VAR n := IIF(op == "+",left+right,IIF(op == "-",left-right,left*right))
            RETURN NumberValue(n,IIF(n < -32768 .OR. n > 32767,'!','%'))
        CASE "/"
            RETURN BasicValue{a:AsMbf(precision,context):Divide(b:AsMbf(precision,context),context)}
        CASE "\"
        CASE "MOD"
            VAR ix := IntegerValue(a)
            VAR iy := IntegerValue(b)
            IF op == "MOD" .AND. ix == iy
                // MATH1 IMOD checks equality before checking the divisor.
                RETURN BasicValue{0,'%'}
            ENDIF
            IF iy == 0
                RETURN BasicValue{BasicMbf.Fault(11,Math.Sign(ix),24,context)}
            ENDIF
            VAR quotient := IIF(op == "\",ix/iy,ix%iy)
            // MATH1 IDIV promotes -32768 divided by -1 to single.
            RETURN NumberValue(quotient,IIF(quotient == 32768,'!','%'))
        CASE "^"
            RETURN BasicMath.Power(a,b,context)
        CASE "AND"
            RETURN BasicValue{IntegerValue(a) & IntegerValue(b),'%'}
        CASE "OR"
            RETURN BasicValue{IntegerValue(a) | IntegerValue(b),'%'}
        CASE "XOR"
            RETURN BasicValue{IntegerValue(a) ~ IntegerValue(b),'%'}
        CASE "EQV"
            RETURN BasicValue{~(IntegerValue(a) ~ IntegerValue(b)),'%'}
        CASE "IMP"
            RETURN BasicValue{(~IntegerValue(a)) | IntegerValue(b),'%'}
        OTHERWISE
            VAR comparison := IIF(kind == '%',x:CompareTo(y),a:AsMbf(precision):CompareTo(b:AsMbf(precision)))
            RETURN BasicValue{IIF(Compare(comparison,op),-1,0),'%'}
        END SWITCH
    END METHOD
    PRIVATE STATIC METHOD Compare(c AS INT, op AS STRING) AS LOGIC
        SWITCH op
        CASE "="
            RETURN c == 0
        CASE "<>"
        CASE "><"
            RETURN c != 0
        CASE "<"
            RETURN c < 0
        CASE ">"
            RETURN c > 0
        CASE "<="
        CASE "=<"
            RETURN c <= 0
        CASE ">="
        CASE "=>"
            RETURN c >= 0
        END SWITCH
        THROW BasicRuntimeException{"Type mismatch"}
    END METHOD
END CLASS
