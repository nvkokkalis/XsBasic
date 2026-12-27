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
        LOCAL result AS BasicValue
        SWITCH name
        CASE "LEFT$"
        CASE "RIGHT$"
        CASE "MID$"
        CASE "INSTR"
        CASE "STRING$"
            result := StringFunction(name,args)
        OTHERWISE
            IF args:Count != 1
                THROW BasicRuntimeException{"Syntax error"}
            ENDIF
            result := SingleArgument(name,args[0],parser:NumericContext)
        END SWITCH
        RETURN parser.FinishFunction(args,result)
    END METHOD

    PRIVATE STATIC METHOD ByteArgument(value AS BasicValue, minimum AS INT) AS INT
        VAR n := BasicArithmetic.IntegerValue(value)
        IF n < minimum .OR. n > 255
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
        RETURN n
    END METHOD

    PRIVATE STATIC METHOD FirstByte(value AS BasicValue) AS BYTE
        VAR bytes := BasicText.Encode(value:StringValue())
        IF bytes:Length == 0
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
        RETURN bytes[0]
    END METHOD

    PRIVATE STATIC METHOD StringFunction(name AS STRING, args AS List<BasicValue>) AS BasicValue
        IF args:Count < 2 .OR. args:Count > 3 .OR. (args:Count == 3 .AND. name != "MID$" .AND. name != "INSTR")
            THROW BasicRuntimeException{"Syntax error"}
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

    PRIVATE STATIC METHOD SingleArgument(name AS STRING, value AS BasicValue, context AS BasicNumericContext) AS BasicValue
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
            RETURN ParseVal(value:StringValue(),context)
        CASE "MKI$"
            RETURN BasicValue{BasicText.Decode(BasicValueBytes.EncodeNumeric(value,'%',context))}
        CASE "MKS$"
            RETURN BasicValue{BasicText.Decode(BasicValueBytes.EncodeNumeric(value,'!',context))}
        CASE "MKD$"
            RETURN BasicValue{BasicText.Decode(BasicValueBytes.EncodeNumeric(value,'#',context))}
        CASE "CVI"
        CASE "CVS"
        CASE "CVD"
            VAR bytes := BasicText.Encode(value:StringValue())
            VAR kind := IIF(name == "CVI",'%',IIF(name == "CVS",'!','#'))
            VAR required := BasicValueBytes.Size(kind)
            IF bytes:Length < required
                THROW BasicRuntimeException{"Illegal function call"}
            ENDIF
            RETURN BasicValueBytes.ReadNumeric(bytes,0,kind)
        CASE "HEX$"
        CASE "OCT$"
            VAR n := Math.Round(value:Numeric(),MidpointRounding.AwayFromZero)
            IF n < -32768 .OR. n > 65535
                THROW BasicRuntimeException{"Overflow"}
            ENDIF
            VAR unsignedValue := IIF(n < 0,(INT)n+65536,(INT)n)
            RETURN BasicValue{Convert.ToString(unsignedValue,IIF(name == "HEX$",16,8)):ToUpperInvariant()}
        OTHERWISE
            RETURN NumericFunction(name,value,context)
        END SWITCH
    END METHOD

    PRIVATE STATIC METHOD ParseVal(text AS STRING, context AS BasicNumericContext) AS BasicValue
        IF text:Contains((CHAR)28) .OR. text:Contains((CHAR)29) .OR. text:Contains((CHAR)31)
            RETURN BasicValue{0,'#'}
        ENDIF
        VAR tokens := BasicLexer.Tokenize(text)
        VAR parser := BasicParser{tokens,BasicVariables{},0}
        LOCAL sign := "" AS STRING
        IF parser:Peek() == "+" .OR. parser:Peek() == "-"
            sign := parser:Take()
        ENDIF
        IF parser:PeekKind() != BasicTokenKind.NumberLiteral
            RETURN BasicValue{0,'#'}
        ENDIF
        VAR literal := parser:Take()
        VAR value := BasicNumericInput.Parse(literal,TRUE,context)
        RETURN IIF(sign == "-",BasicArithmetic.Unary("-",value),value)
    END METHOD

    PRIVATE STATIC METHOD NumericFunction(name AS STRING, value AS BasicValue, context AS BasicNumericContext) AS BasicValue
        VAR n := value:Numeric()
        SWITCH name
        CASE "CINT"
            RETURN BasicArithmetic.NumberValue(value,'%',context)
        CASE "CSNG"
            RETURN BasicArithmetic.NumberValue(value,'!',context)
        CASE "CDBL"
            RETURN BasicArithmetic.NumberValue(value,'#',context)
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
                THROW BasicRuntimeException{"Illegal function call"}
            ENDIF
            RETURN BasicArithmetic.NumberValue(Math.Sqrt(n),'!')
        CASE "LOG"
            IF n <= 0
                THROW BasicRuntimeException{"Illegal function call"}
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
        THROW BasicRuntimeException{"Syntax error"}
    END METHOD
END CLASS
