USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Linq
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicFunctions
    PRIVATE STATIC INITONLY _names := HashSet<STRING>{("ABS ASC ATN CDBL CHR$ CINT COS CSNG CVI CVS CVD EXP FIX HEX$ INSTR INT LEFT$ LEN LOG MID$ MKD$ MKI$ MKS$ OCT$ RIGHT$ SGN SIN SPACE$ SQR STR$ STRING$ TAN VAL"):Split(' '),StringComparer.OrdinalIgnoreCase} AS HashSet<STRING>

    PUBLIC STATIC METHOD Contains(name AS STRING) AS LOGIC
        RETURN _names:Contains(name)
    END METHOD

    PUBLIC STATIC METHOD Evaluate(name AS STRING, parser AS BasicParser) AS BasicValue
        parser:Require("(")
        VAR args := List<BasicValue>{}
        REPEAT
            args:Add(parser:Expression(1))
        UNTIL !parser:Match(",")
        parser:Require(")")
        SWITCH name
        CASE "LEFT$"
        CASE "RIGHT$"
        CASE "MID$"
        CASE "INSTR"
        CASE "STRING$"
            RETURN StringFunction(name,args)
        OTHERWISE
            IF args:Count != 1
                THROW InvalidOperationException{"Syntax error"}
            ENDIF
            RETURN SingleArgument(name,args[0])
        END SWITCH
    END METHOD

    PRIVATE STATIC METHOD ByteArgument(value AS BasicValue, minimum AS INT) AS INT
        VAR n := BasicArithmetic.IntegerValue(value)
        IF n < minimum .OR. n > 255
            THROW InvalidOperationException{"Illegal function call"}
        ENDIF
        RETURN n
    END METHOD

    PRIVATE STATIC METHOD FirstByte(value AS BasicValue) AS BYTE
        VAR bytes := BasicText.Encode(value:StringValue())
        IF bytes:Length == 0
            THROW InvalidOperationException{"Illegal function call"}
        ENDIF
        RETURN bytes[0]
    END METHOD

    PRIVATE STATIC METHOD StringFunction(name AS STRING, args AS List<BasicValue>) AS BasicValue
        IF args:Count < 2 .OR. args:Count > 3 .OR. (args:Count == 3 .AND. name != "MID$" .AND. name != "INSTR")
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        IF name == "STRING$"
            VAR repeatCount := ByteArgument(args[0],0)
            VAR code := IIF(args[1]:Kind == '$',FirstByte(args[1]),(BYTE)ByteArgument(args[1],0))
            RETURN BasicValue{String{BasicText.Decode(<BYTE>{code})[0],repeatCount}}
        ENDIF
        IF name == "INSTR"
            VAR offset := IIF(args:Count == 3,ByteArgument(args[0],1),1)
            VAR parent := args[args:Count-2]:StringValue()
            VAR child := args[args:Count-1]:StringValue()
            IF offset > parent:Length
                RETURN BasicValue{0,'%'}
            ENDIF
            RETURN BasicValue{parent:IndexOf(child,offset-1,StringComparison.Ordinal)+1,'%'}
        ENDIF
        VAR text := args[0]:StringValue()
        VAR count := ByteArgument(args[1],IIF(name == "MID$",1,0))
        IF name == "LEFT$"
            RETURN BasicValue{text:Substring(0,Math.Min(count,text:Length))}
        ELSEIF name == "RIGHT$"
            RETURN BasicValue{text:Substring(Math.Max(0,text:Length-count))}
        ENDIF
        VAR length := IIF(args:Count == 3,ByteArgument(args[2],0),255)
        IF count > text:Length
            RETURN BasicValue{""}
        ENDIF
        RETURN BasicValue{text:Substring(count-1,Math.Min(length,text:Length-count+1))}
    END METHOD

    PRIVATE STATIC METHOD SingleArgument(name AS STRING, value AS BasicValue) AS BasicValue
        SWITCH name
        CASE "LEN"
            RETURN BasicValue{BasicText.Encode(value:StringValue()):Length,'%'}
        CASE "ASC"
            RETURN BasicValue{FirstByte(value),'%'}
        CASE "CHR$"
            RETURN BasicValue{BasicText.Decode(<BYTE>{(BYTE)ByteArgument(value,0)})}
        CASE "SPACE$"
            RETURN BasicValue{String{' ',ByteArgument(value,0)}}
        CASE "STR$"
            RETURN BasicValue{value:NumberText()}
        CASE "VAL"
            RETURN ParseVal(value:StringValue())
        CASE "MKI$"
            VAR n := BasicArithmetic.IntegerValue(value)
            RETURN BasicValue{BasicText.Decode(<BYTE>{(BYTE)(n & 255),(BYTE)((n >> 8) & 255)})}
        CASE "MKS$"
            RETURN BasicValue{BasicText.Decode(value:AsMbf(24):ToBytes())}
        CASE "MKD$"
            RETURN BasicValue{BasicText.Decode(value:AsMbf(56):ToBytes())}
        CASE "CVI"
        CASE "CVS"
        CASE "CVD"
            VAR bytes := BasicText.Encode(value:StringValue())
            VAR required := IIF(name == "CVI",2,IIF(name == "CVS",4,8))
            IF bytes:Length < required
                THROW InvalidOperationException{"Illegal function call"}
            ENDIF
            IF name == "CVI"
                VAR n := (INT)bytes[0]+((INT)bytes[1] << 8)
                RETURN BasicValue{IIF(n > 32767,n-65536,n),'%'}
            ENDIF
            RETURN BasicValue{BasicMbf.FromBytes(bytes:Take(required):ToArray())}
        CASE "HEX$"
        CASE "OCT$"
            VAR n := Math.Round(value:Numeric(),MidpointRounding.AwayFromZero)
            IF n < -32768 .OR. n > 65535
                THROW InvalidOperationException{"Overflow"}
            ENDIF
            VAR unsignedValue := IIF(n < 0,(INT)n+65536,(INT)n)
            RETURN BasicValue{Convert.ToString(unsignedValue,IIF(name == "HEX$",16,8)):ToUpperInvariant()}
        OTHERWISE
            RETURN NumericFunction(name,value)
        END SWITCH
    END METHOD

    PRIVATE STATIC METHOD ParseVal(text AS STRING) AS BasicValue
        IF text:Contains((CHAR)28) .OR. text:Contains((CHAR)29) .OR. text:Contains((CHAR)31)
            RETURN BasicValue{0,'#'}
        ENDIF
        VAR tokens := BasicLexer.Tokenize(text:Replace(" ",""):Replace(e"\t",""))
        VAR parser := BasicParser{tokens,BasicVariables{},0}
        LOCAL sign := "" AS STRING
        IF parser:Peek() == "+" .OR. parser:Peek() == "-"
            sign := parser:Take()
        ENDIF
        IF parser:PeekKind() != BasicTokenKind.NumberLiteral
            RETURN BasicValue{0,'#'}
        ENDIF
        VAR literal := parser:Take()
        VAR value := IIF(literal:StartsWith("&"),BasicArithmetic.ParseLiteral(literal),BasicValue{BasicMbf.FromDecimal(literal:TrimEnd('!','#','%'),56)})
        RETURN IIF(sign == "-",BasicArithmetic.Unary("-",value),value)
    END METHOD

    PRIVATE STATIC METHOD NumericFunction(name AS STRING, value AS BasicValue) AS BasicValue
        VAR n := value:Numeric()
        SWITCH name
        CASE "CINT"
            RETURN BasicArithmetic.NumberValue(value,'%')
        CASE "CSNG"
            RETURN BasicArithmetic.NumberValue(value,'!')
        CASE "CDBL"
            RETURN BasicArithmetic.NumberValue(value,'#')
        CASE "ABS"
            RETURN IIF(n < 0,BasicArithmetic.Unary("-",value),value)
        CASE "SGN"
            RETURN BasicValue{Math.Sign(n),'%'}
        CASE "INT"
        CASE "FIX"
            IF value:Floating == NULL
                RETURN value
            ENDIF
            RETURN BasicValue{value:Floating:Integral(name == "INT")}
        CASE "SQR"
            IF n < 0
                THROW InvalidOperationException{"Illegal function call"}
            ENDIF
            RETURN BasicArithmetic.NumberValue(Math.Sqrt(n),'!')
        CASE "LOG"
            IF n <= 0
                THROW InvalidOperationException{"Illegal function call"}
            ENDIF
            RETURN BasicArithmetic.NumberValue(Math.Log(n),'!')
        CASE "EXP"
            RETURN BasicArithmetic.NumberValue(Math.Exp(n),'!')
        CASE "SIN"
            RETURN BasicArithmetic.NumberValue(Math.Sin(n),'!')
        CASE "COS"
            RETURN BasicArithmetic.NumberValue(Math.Cos(n),'!')
        CASE "TAN"
            RETURN BasicArithmetic.NumberValue(Math.Tan(n),'!')
        CASE "ATN"
            RETURN BasicArithmetic.NumberValue(Math.Atan(n),'!')
        END SWITCH
        THROW InvalidOperationException{"Syntax error"}
    END METHOD
END CLASS
