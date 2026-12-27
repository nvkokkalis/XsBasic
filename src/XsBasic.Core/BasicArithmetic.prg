USING System
USING System.Globalization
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
        IF kind == '%'
            RETURN BasicValue{IntegerValue(value),kind}
        ENDIF
        RETURN BasicValue{value:AsMbf(IIF(kind == '!',24,56))}
    END METHOD
    PUBLIC STATIC METHOD ParseLiteral(text AS STRING) AS BasicValue
        VAR s := text:ToUpperInvariant():Replace(" ",""):Replace(e"\t","")
        IF s:StartsWith("&")
            VAR radix := IIF(s:StartsWith("&H"),16,8)
            VAR start := IIF(s:StartsWith("&H") .OR. s:StartsWith("&O"),2,1)
            LOCAL n := 0 AS INT
            FOR VAR index := start UPTO s:Length-1
                VAR digit := "0123456789ABCDEF":IndexOf(s[index])
                IF digit < 0 .OR. digit >= radix
                    THROW BasicRuntimeException{"Syntax error"}
                ENDIF
                n := n*radix+digit
                IF n > 65535
                    THROW BasicRuntimeException{"Overflow"}
                ENDIF
            NEXT
            RETURN BasicValue{IIF(n > 32767,n-65536,n),'%'}
        ENDIF
        VAR explicitDouble := s:EndsWith("#") .OR. s:Contains("D")
        VAR explicitSingle := s:EndsWith("!") .OR. s:Contains("E")
        s := s:TrimEnd('!','#','%'):Replace('D','E')
        IF !explicitDouble .AND. !explicitSingle .AND. Int32.TryParse(s,NumberStyles.Integer,CultureInfo.InvariantCulture,OUT VAR integer) .AND. integer >= -32768 .AND. integer <= 32767
            RETURN BasicValue{integer,'%'}
        ENDIF
        VAR digits := s:Replace(".",""):TrimStart('+','-','0')
        VAR precision := IIF(explicitDouble .OR. (!explicitSingle .AND. digits:Length > 7),56,24)
        RETURN BasicValue{BasicMbf.FromDecimal(s,precision)}
    END METHOD

    PUBLIC STATIC METHOD Unary(op AS STRING, value AS BasicValue) AS BasicValue
        VAR n := value:Numeric()
        IF op == "NOT"
            RETURN BasicValue{~IntegerValue(value),'%'}
        ENDIF
        IF op == "+"
            RETURN value
        ENDIF
        IF value:Floating != NULL
            RETURN BasicValue{value:Floating:Negate()}
        ENDIF
        RETURN NumberValue(-n,IIF(n == -32768,'!','%'))
    END METHOD

    PUBLIC STATIC METHOD Binary(a AS BasicValue, op AS STRING, b AS BasicValue) AS BasicValue
        IF a:Kind == '$' .AND. b:Kind == '$'
            IF op == "+"
                IF a:Text:Length+b:Text:Length > 255
                    THROW BasicRuntimeException{"String too long"}
                ENDIF
                RETURN BasicValue{a:Text+b:Text}
            ENDIF
            RETURN BasicValue{IIF(Compare(BasicText.Compare(a:Text,b:Text),op),-1,0),'%'}
        ENDIF
        VAR x := a:Numeric()
        VAR y := b:Numeric()
        LOCAL n AS REAL8
        VAR kind := IIF(a:Kind == '#' .OR. b:Kind == '#','#',IIF(a:Kind == '%' .AND. b:Kind == '%','%','!'))
        VAR precision := IIF(kind == '#',56,24)
        SWITCH op
        CASE "+"
        CASE "-"
        CASE "*"
            IF kind != '%'
                VAR first := a:AsMbf(precision)
                VAR second := b:AsMbf(precision)
                IF op == "+"
                    RETURN BasicValue{first:Add(second)}
                ELSEIF op == "-"
                    RETURN BasicValue{first:Add(second:Negate())}
                ENDIF
                RETURN BasicValue{first:Multiply(second)}
            ENDIF
            n := IIF(op == "+",x+y,IIF(op == "-",x-y,x*y))
            RETURN NumberValue(n,IIF(n < -32768 .OR. n > 32767,'!','%'))
        CASE "/"
            RETURN BasicValue{a:AsMbf(precision):Divide(b:AsMbf(precision))}
        CASE "\"
        CASE "MOD"
            VAR ix := IntegerValue(a)
            VAR iy := IntegerValue(b)
            IF iy == 0
                THROW BasicRuntimeException{"Division by zero"}
            ENDIF
            n := IIF(op == "\",Math.Truncate((REAL8)ix/iy),ix%iy)
            RETURN NumberValue(n,'%')
        CASE "^"
            IF x == 0 .AND. y < 0
                THROW BasicRuntimeException{"Division by zero"}
            ENDIF
            IF x < 0 .AND. y != Math.Truncate(y)
                THROW BasicRuntimeException{"Illegal function call"}
            ENDIF
            RETURN NumberValue(Math.Pow(x,y),'!')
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
