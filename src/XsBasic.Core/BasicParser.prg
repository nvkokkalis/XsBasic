USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicParser
    PUBLIC PROPERTY Tokens AS List<STRING> AUTO GET
    PUBLIC PROPERTY Position AS INT AUTO GET SET
    PRIVATE INITONLY vars AS BasicVariables
    PUBLIC CONSTRUCTOR(tokens AS List<STRING>, vars AS BasicVariables, position AS INT)
        SELF:Tokens := tokens
        SELF:vars := vars
        SELF:Position := position
    END CONSTRUCTOR
    PUBLIC METHOD Peek() AS STRING
        RETURN IIF(Position < Tokens:Count, Tokens[Position]:ToUpperInvariant(), "")
    END METHOD
    PUBLIC METHOD Take() AS STRING
        IF Position >= Tokens:Count
            THROW InvalidOperationException{"Missing operand"}
        ENDIF
        VAR s := Tokens[Position]
        Position++
        RETURN s
    END METHOD
    PUBLIC METHOD Match(s AS STRING) AS LOGIC
        IF Peek() == s
            Position++
            RETURN TRUE
        ENDIF
        RETURN FALSE
    END METHOD
    PUBLIC METHOD Require(s AS STRING) AS VOID
        IF !Match(s)
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
    END METHOD
    PRIVATE STATIC METHOD Precedence(op AS STRING) AS INT
        SWITCH op
        CASE "OR"
        CASE "XOR"
        CASE "EQV"
        CASE "IMP"
            RETURN 1
        CASE "AND"
            RETURN 2
        CASE "="
        CASE "<>"
        CASE "<"
        CASE ">"
        CASE "<="
        CASE ">="
            RETURN 4
        CASE "+"
        CASE "-"
            RETURN 5
        CASE "MOD"
            RETURN 6
        CASE "\"
            RETURN 7
        CASE "*"
        CASE "/"
            RETURN 8
        CASE "^"
            RETURN 10
        END SWITCH
        RETURN 0
    END METHOD
    PUBLIC METHOD Expression(minimum AS INT) AS BasicValue
        LOCAL left AS BasicValue
        VAR s := Take()
        IF s == "("
            left := Expression(1)
            Require(")")
        ELSEIF s == "+" .OR. s == "-"
            VAR n := Expression(9):Numeric()
            left := BasicValue{IIF(s == "-", -n,n), '!'}
        ELSEIF s:Equals("NOT",StringComparison.OrdinalIgnoreCase)
            left := BasicValue{~(INT)Expression(3):Numeric(), '%'}
        ELSEIF s:StartsWith(e"\"")
            left := BasicValue{s:Substring(1):TrimEnd('"')}
        ELSEIF Double.TryParse(s:TrimEnd('!','#','%'):Replace('D','E'):Replace('d','e'), NumberStyles.Float, CultureInfo.InvariantCulture, OUT VAR parsed)
            left := BasicValue{parsed, IIF(s:EndsWith("#"), '#', '!')}
        ELSEIF Char.IsLetter(s[0])
            left := vars:GetValue(s)
        ELSE
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        DO WHILE Precedence(Peek()) >= minimum
            VAR op := Take():ToUpperInvariant()
            VAR right := Expression(Precedence(op)+1)
            left := ApplyOperator(left,op,right)
        ENDDO
        RETURN left
    END METHOD
    PRIVATE STATIC METHOD ApplyOperator(a AS BasicValue, op AS STRING, b AS BasicValue) AS BasicValue
        IF a:Kind == '$' .AND. b:Kind == '$'
            IF op == "+"
                RETURN BasicValue{a:Text+b:Text}
            ENDIF
            VAR comparison := String.CompareOrdinal(a:Text,b:Text)
            RETURN BasicValue{IIF(Compare(comparison,op),-1,0),'%'}
        ENDIF
        VAR x := a:Numeric()
        VAR y := b:Numeric()
        LOCAL n AS REAL8
        SWITCH op
        CASE "+"
            n := x+y
        CASE "-"
            n := x-y
        CASE "*"
            n := x*y
        CASE "/"
        CASE "\"
        CASE "MOD"
            IF y == 0
                THROW InvalidOperationException{"Division by zero"}
            ENDIF
            n := IIF(op == "/",x/y,IIF(op == "\",Math.Truncate(x/y),x%y))
        CASE "^"
            n := Math.Pow(x,y)
        CASE "AND"
            n := (INT)x & (INT)y
        CASE "OR"
            n := (INT)x | (INT)y
        CASE "XOR"
            n := (INT)x ~ (INT)y
        CASE "EQV"
            n := ~((INT)x ~ (INT)y)
        CASE "IMP"
            n := (~(INT)x) | (INT)y
        OTHERWISE
            RETURN BasicValue{IIF(Compare(x:CompareTo(y),op),-1,0),'%'}
        END SWITCH
        RETURN BasicValue{n,IIF(a:Kind == '#' .OR. b:Kind == '#','#','!')}
    END METHOD
    PRIVATE STATIC METHOD Compare(c AS INT, op AS STRING) AS LOGIC
        SWITCH op
        CASE "="
            RETURN c == 0
        CASE "<>"
            RETURN c != 0
        CASE "<"
            RETURN c < 0
        CASE ">"
            RETURN c > 0
        CASE "<="
            RETURN c <= 0
        CASE ">="
            RETURN c >= 0
        END SWITCH
        THROW InvalidOperationException{"Type mismatch"}
    END METHOD
END CLASS
