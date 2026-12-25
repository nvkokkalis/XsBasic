USING System
USING System.Globalization
NAMESPACE XsBasic.Core

// BASIC-specific conversions and operators. Floating storage here remains
// provisional IEEE storage until the MBF arithmetic phase.
PUBLIC STATIC CLASS BasicArithmetic
    PUBLIC STATIC METHOD IntegerValue(n AS REAL8) AS INT
        VAR rounded := Math.Round(n,MidpointRounding.AwayFromZero)
        IF !Double.IsFinite(rounded) .OR. rounded < -32768 .OR. rounded > 32767
            THROW InvalidOperationException{"Overflow"}
        ENDIF
        RETURN (INT)rounded
    END METHOD

    PUBLIC STATIC METHOD NumberValue(n AS REAL8, kind AS CHAR) AS BasicValue
        IF kind == '%'
            RETURN BasicValue{IntegerValue(n),kind}
        ENDIF
        IF !Double.IsFinite(n) .OR. Math.Abs(n) > 1.7014118346046923e38
            THROW InvalidOperationException{"Overflow"}
        ENDIF
        IF kind == '!'
            n := (REAL4)n
        ENDIF
        RETURN BasicValue{n,kind}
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
                    THROW InvalidOperationException{"Syntax error"}
                ENDIF
                n := n*radix+digit
                IF n > 65535
                    THROW InvalidOperationException{"Overflow"}
                ENDIF
            NEXT
            RETURN BasicValue{IIF(n > 32767,n-65536,n),'%'}
        ENDIF
        LOCAL kind := '%' AS CHAR
        IF s:EndsWith("#") .OR. s:Contains("D")
            kind := '#'
        ELSEIF s:EndsWith("!") .OR. s:Contains(".") .OR. s:Contains("E")
            kind := '!'
        ENDIF
        s := s:TrimEnd('!','#','%'):Replace('D','E')
        IF s == "."
            s := "0"
        ENDIF
        IF !Double.TryParse(s,NumberStyles.Float,CultureInfo.InvariantCulture,OUT VAR parsed)
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        IF kind == '%' .AND. (parsed > 32767 .OR. parsed < -32768)
            kind := IIF(s:TrimStart('0'):Length > 7,'#','!')
        ENDIF
        RETURN NumberValue(parsed,kind)
    END METHOD

    PUBLIC STATIC METHOD Unary(op AS STRING, value AS BasicValue) AS BasicValue
        VAR n := value:Numeric()
        IF op == "NOT"
            RETURN BasicValue{~IntegerValue(n),'%'}
        ENDIF
        IF op == "+"
            RETURN value
        ENDIF
        VAR kind := IIF(value:Kind == '%' .AND. n == -32768,'!',value:Kind)
        RETURN NumberValue(-n,kind)
    END METHOD

    PUBLIC STATIC METHOD Binary(a AS BasicValue, op AS STRING, b AS BasicValue) AS BasicValue
        IF a:Kind == '$' .AND. b:Kind == '$'
            IF op == "+"
                IF a:Text:Length+b:Text:Length > 255
                    THROW InvalidOperationException{"String too long"}
                ENDIF
                RETURN BasicValue{a:Text+b:Text}
            ENDIF
            RETURN BasicValue{IIF(Compare(String.CompareOrdinal(a:Text,b:Text),op),-1,0),'%'}
        ENDIF
        VAR x := a:Numeric()
        VAR y := b:Numeric()
        LOCAL n AS REAL8
        LOCAL kind := IIF(a:Kind == '#' .OR. b:Kind == '#','#',IIF(a:Kind == '%' .AND. b:Kind == '%','%','!')) AS CHAR
        SWITCH op
        CASE "+"
            n := x+y
        CASE "-"
            n := x-y
        CASE "*"
            n := x*y
        CASE "/"
            IF y == 0
                THROW InvalidOperationException{"Division by zero"}
            ENDIF
            n := x/y
            IF kind == '%'
                kind := '!'
            ENDIF
        CASE "\"
        CASE "MOD"
            VAR ix := IntegerValue(x)
            VAR iy := IntegerValue(y)
            IF iy == 0
                THROW InvalidOperationException{"Division by zero"}
            ENDIF
            n := IIF(op == "\",Math.Truncate((REAL8)ix/iy),ix%iy)
            RETURN NumberValue(n,'%')
        CASE "^"
            IF x == 0 .AND. y < 0
                THROW InvalidOperationException{"Division by zero"}
            ENDIF
            IF x < 0 .AND. y != Math.Truncate(y)
                THROW InvalidOperationException{"Illegal function call"}
            ENDIF
            n := Math.Pow(x,y)
            kind := '!'
        CASE "AND"
            RETURN BasicValue{IntegerValue(x) & IntegerValue(y),'%'}
        CASE "OR"
            RETURN BasicValue{IntegerValue(x) | IntegerValue(y),'%'}
        CASE "XOR"
            RETURN BasicValue{IntegerValue(x) ~ IntegerValue(y),'%'}
        CASE "EQV"
            RETURN BasicValue{~(IntegerValue(x) ~ IntegerValue(y)),'%'}
        CASE "IMP"
            RETURN BasicValue{(~IntegerValue(x)) | IntegerValue(y),'%'}
        OTHERWISE
            RETURN BasicValue{IIF(Compare(x:CompareTo(y),op),-1,0),'%'}
        END SWITCH
        IF kind == '%' .AND. (n < -32768 .OR. n > 32767)
            kind := '!'
        ENDIF
        RETURN NumberValue(n,kind)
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
        THROW InvalidOperationException{"Type mismatch"}
    END METHOD
END CLASS
