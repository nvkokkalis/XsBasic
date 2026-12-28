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
        args:Add(parser:Expression(1))
        LOCAL result AS BasicValue
        SWITCH name
        CASE "LEFT$"
        CASE "RIGHT$"
        CASE "MID$"
            parser:Require(",")
            args[0]:StringValue()
            args:Add(parser:Expression(1))
            ByteArgument(args[1],IIF(name == "MID$",1,0))
            IF name == "MID$" .AND. parser:Match(",")
                args:Add(parser:Expression(1))
            ENDIF
            parser:Require(")")
            result := StringFunction(name,args,parser:CodePage)
        CASE "INSTR"
            // BISTRS INSTR chooses its two- or three-argument form by
            // the first argument's type, before evaluating later operands.
            IF args[0]:Kind != '$'
                ByteArgument(args[0],1)
                parser:Require(",")
                args:Add(parser:Expression(1))
                args[1]:StringValue()
            ENDIF
            parser:Require(",")
            args:Add(parser:Expression(1))
            parser:Require(")")
            result := StringFunction(name,args,parser:CodePage)
        CASE "STRING$"
            ByteArgument(args[0],0)
            parser:Require(",")
            args:Add(parser:Expression(1))
            parser:Require(")")
            result := StringFunction(name,args,parser:CodePage)
        OTHERWISE
            parser:Require(")")
            // ABS and INT leave string operands in the original descriptor.
            IF (name == "ABS" .OR. name == "INT") .AND. args[0]:Kind == '$'
                RETURN args[0]
            ENDIF
            result := SingleArgument(name,args[0],parser:NumericContext,parser:CodePage)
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

    PRIVATE STATIC METHOD FirstByte(value AS BasicValue, page AS BasicCodePage) AS BYTE
        VAR bytes := page:Encode(value:StringValue())
        IF bytes:Length == 0
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
        RETURN bytes[0]
    END METHOD

    PRIVATE STATIC METHOD StringFunction(name AS STRING, args AS List<BasicValue>, page AS BasicCodePage) AS BasicValue
        IF name == "STRING$"
            VAR repeatCount := ByteArgument(args[0],0)
            VAR code := IIF(args[1]:Kind == '$',FirstByte(args[1],page),(BYTE)ByteArgument(args[1],0))
            RETURN BasicValue{String{page:DecodeCharacter(code),repeatCount}}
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

    PRIVATE STATIC METHOD SingleArgument(name AS STRING, value AS BasicValue, context AS BasicNumericContext, page AS BasicCodePage) AS BasicValue
        SWITCH name
        CASE "LEN"
            RETURN BasicValue{page:Encode(value:StringValue()):Length,'%'}
        CASE "ASC"
            RETURN BasicValue{FirstByte(value,page),'%'}
        CASE "CHR$"
            RETURN BasicValue{page:Decode(<BYTE>{(BYTE)ByteArgument(value,0)})}
        CASE "SPACE$"
            RETURN BasicValue{String{' ',ByteArgument(value,0)}}
        CASE "STR$"
            RETURN BasicValue{value:NumberText()}
        CASE "VAL"
            RETURN BasicFieldReader.Val(value:StringValue(),context,page)
        CASE "MKI$"
            RETURN BasicValue{page:Decode(BasicValueBytes.EncodeNumeric(value,'%',context))}
        CASE "MKS$"
            RETURN BasicValue{page:Decode(BasicValueBytes.EncodeNumeric(value,'!',context))}
        CASE "MKD$"
            RETURN BasicValue{page:Decode(BasicValueBytes.EncodeNumeric(value,'#',context))}
        CASE "CVI"
        CASE "CVS"
        CASE "CVD"
            VAR bytes := page:Encode(value:StringValue())
            VAR kind := IIF(name == "CVI",'%',IIF(name == "CVS",'!','#'))
            VAR required := BasicValueBytes.Size(kind)
            IF bytes:Length < required
                THROW BasicRuntimeException{"Illegal function call"}
            ENDIF
            RETURN BasicValueBytes.ReadNumeric(bytes,0,kind)
        CASE "HEX$"
        CASE "OCT$"
            VAR unsignedValue := BasicArithmetic.WordValue(value)
            RETURN BasicValue{Convert.ToString(unsignedValue,IIF(name == "HEX$",16,8)):ToUpperInvariant()}
        OTHERWISE
            RETURN NumericFunction(name,value,context)
        END SWITCH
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
        CASE "LOG"
        CASE "EXP"
        CASE "SIN"
        CASE "COS"
        CASE "TAN"
        CASE "ATN"
            RETURN BasicMath.Evaluate(name,value,context)
        END SWITCH
        THROW BasicRuntimeException{"Syntax error"}
    END METHOD
END CLASS
