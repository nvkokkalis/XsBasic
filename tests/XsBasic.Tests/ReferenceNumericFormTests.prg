USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ReferenceNumericFormTests
    PRIVATE STATIC METHOD Evaluate(source AS STRING) AS BasicValue
        VAR parser := BasicParser{BasicLexer.Tokenize(source),BasicVariables{},0}
        VAR result := parser:Expression(1)
        Assert.Equal("",parser:Peek())
        RETURN result
    END METHOD

    [Theory];
    [InlineData(e"ABS(&H8000)",32768.0,'!')];
    [InlineData(e"ABS(-3#)",3.0,'#')];
    [InlineData(e"ASC(CHR$(255))",255.0,'%')];
    [InlineData(e"CDBL(2)",2.0,'#')];
    [InlineData(e"CINT(-2.5)",-3.0,'%')];
    [InlineData(e"CINT(2.5)",3.0,'%')];
    [InlineData(e"CSNG(2#)",2.0,'!')];
    [InlineData(e"CVI(MKI$(-3)+\"X\")",-3.0,'%')];
    [InlineData(e"CVS(MKS$(-2.5)+\"X\")",-2.5,'!')];
    [InlineData(e"CVD(MKD$(-2.5#)+\"X\")",-2.5,'#')];
    [InlineData(e"FIX(-1.75#)",-1.0,'#')];
    [InlineData(e"INT(-1.75#)",-2.0,'#')];
    [InlineData(e"INT(2)",2.0,'%')];
    [InlineData(e"FIX(1.75!)",1.0,'!')];
    [InlineData(e"SGN(-1#)",-1.0,'%')];
    [InlineData(e"SGN(0)",0.0,'%')];
    [InlineData(e"SGN(8!)",1.0,'%')];
    [InlineData(e"INSTR(\"ABCDE\",\"CD\")",3.0,'%')];
    [InlineData(e"INSTR(\"\",\"\")",0.0,'%')];
    [InlineData(e"INSTR(3,\"ABCDE\",\"\")",3.0,'%')];
    [InlineData(e"INSTR(6,\"ABCDE\",\"\")",0.0,'%')];
    [InlineData(e"LEN(STRING$(255,65))",255.0,'%')];
    [InlineData(e"VAL(\"123.5X\")",123.5,'#')];
    [InlineData(e"VAL(\"&O10\")",8.0,'%')];
    [InlineData(e"VAL(\"-&H10\")",0.0,'#')];
    [InlineData(e"VAL(\" +&O10\")",0.0,'#')];
    [InlineData(e"VAL(\"&HFFFF\")",-1.0,'%')];
    [InlineData(e"ATN(0)",0.0,'!')];
    [InlineData(e"COS(0)",1.0,'!')];
    [InlineData(e"SIN(0)",0.0,'!')];
    [InlineData(e"TAN(0)",0.0,'!')];
    [InlineData(e"EXP(0)",1.0,'!')];
    [InlineData(e"LOG(1)",0.0,'!')];
    [InlineData(e"SQR(0)",0.0,'!')];
    PUBLIC METHOD NumericFunctionTypesAndValues(source AS STRING, expected AS REAL8, kind AS CHAR) AS VOID
        VAR result := Evaluate(source)
        Assert.Equal(kind,result:Kind)
        Assert.Equal(expected,result:Numeric())
    END METHOD

    [Theory];
    [InlineData(e"CHR$(65)",e"A")];
    [InlineData(e"HEX$(65535)",e"FFFF")];
    [InlineData(e"OCT$(65535)",e"177777")];
    [InlineData(e"LEFT$(\"ABC\",0)",e"")];
    [InlineData(e"LEFT$(\"ABC\",255)",e"ABC")];
    [InlineData(e"RIGHT$(\"ABC\",255)",e"ABC")];
    [InlineData(e"RIGHT$(\"ABC\",0)",e"")];
    [InlineData(e"MID$(\"ABC\",2)",e"BC")];
    [InlineData(e"MID$(\"ABC\",1,0)",e"")];
    [InlineData(e"MID$(\"ABC\",2,255)",e"BC")];
    [InlineData(e"MID$(\"ABC\",255)",e"")];
    [InlineData(e"STRING$(3,65)",e"AAA")];
    [InlineData(e"STRING$(3,\"AB\")",e"AAA")];
    [InlineData(e"SPACE$(0)",e"")];
    [InlineData(e"STR$(-2.5)",e"-2.5")];
    [InlineData(e"+\"AB\"",e"AB")];
    [InlineData(e"-\"AB\"",e"AB")];
    [InlineData(e"--\"AB\"",e"AB")];
    [InlineData(e"ABS(\"AB\")",e"AB")];
    [InlineData(e"ABS(\"\")",e"")];
    [InlineData(e"INT(\"AB\")",e"AB")];
    [InlineData(e"INT(\"\")",e"")];
    PUBLIC METHOD StringFunctionForms(source AS STRING, expected AS STRING) AS VOID
        Assert.Equal(expected,Evaluate(source):StringValue())
    END METHOD

    [Theory];
    [InlineData(e"ABS(1,1/0)",2)];
    [InlineData(e"ABS()",2)];
    [InlineData(e"ASC(\"\")",5)];
    [InlineData(e"ASC(1)",13)];
    [InlineData(e"ATN(\"X\")",13)];
    [InlineData(e"CDBL(\"X\")",13)];
    [InlineData(e"CHR$(-1)",5)];
    [InlineData(e"CHR$(256)",5)];
    [InlineData(e"CHR$(32768)",6)];
    [InlineData(e"CINT(32768)",6)];
    [InlineData(e"CINT(\"X\")",13)];
    [InlineData(e"COS(\"X\")",13)];
    [InlineData(e"CSNG(\"X\")",13)];
    [InlineData(e"CVI(\"A\")",5)];
    [InlineData(e"CVS(\"ABC\")",5)];
    [InlineData(e"CVD(\"ABCDEFG\")",5)];
    [InlineData(e"CVI(1)",13)];
    [InlineData(e"CVS(1)",13)];
    [InlineData(e"CVD(1)",13)];
    [InlineData(e"EXP(\"X\")",13)];
    [InlineData(e"FIX(\"X\")",13)];
    [InlineData(e"HEX$(65536)",6)];
    [InlineData(e"HEX$(\"X\")",13)];
    [InlineData(e"INSTR(0,\"A\",\"A\")",5)];
    [InlineData(e"INSTR(256,\"A\",\"A\")",5)];
    [InlineData(e"INSTR(32768,\"A\",\"A\")",6)];
    [InlineData(e"INSTR(1,2,\"A\")",13)];
    [InlineData(e"INSTR(\"A\",\"A\",1)",2)];
    [InlineData(e"INSTR(1,\"A\")",2)];
    [InlineData(e"LEFT$(\"A\",-1)",5)];
    [InlineData(e"LEFT$(\"A\",256)",5)];
    [InlineData(e"LEFT$(1,2)",13)];
    [InlineData(e"LEN(1)",13)];
    [InlineData(e"LOG(0)",5)];
    [InlineData(e"LOG(-1)",5)];
    [InlineData(e"LOG(\"X\")",13)];
    [InlineData(e"MID$(\"A\",0)",5)];
    [InlineData(e"MID$(\"A\",1,-1)",5)];
    [InlineData(e"MID$(\"A\",1,256)",5)];
    [InlineData(e"MID$(\"A\",1,1,1)",2)];
    [InlineData(e"MKD$(\"A\")",13)];
    [InlineData(e"MKS$(\"A\")",13)];
    [InlineData(e"MKI$(32768)",6)];
    [InlineData(e"MKI$(\"A\")",13)];
    [InlineData(e"OCT$(-32769)",6)];
    [InlineData(e"OCT$(\"A\")",13)];
    [InlineData(e"RIGHT$(\"A\",256)",5)];
    [InlineData(e"RIGHT$(\"A\",1,1)",2)];
    [InlineData(e"RND(\"A\")",13)];
    [InlineData(e"SGN(\"A\")",13)];
    [InlineData(e"SIN(\"A\")",13)];
    [InlineData(e"SPACE$(-1)",5)];
    [InlineData(e"SPACE$(256)",5)];
    [InlineData(e"SQR(-1)",5)];
    [InlineData(e"SQR(\"A\")",13)];
    [InlineData(e"STR$(\"A\")",13)];
    [InlineData(e"STRING$(1,\"\")",5)];
    [InlineData(e"STRING$(-1,65)",5)];
    [InlineData(e"STRING$(1,256)",5)];
    [InlineData(e"STRING$(1,1,1)",2)];
    [InlineData(e"TAN(\"A\")",13)];
    [InlineData(e"VAL(1)",13)];
    [InlineData(e"1+",22)];
    [InlineData(e"1+:PRINT",22)];
    [InlineData(e"1+ELSE",22)];
    [InlineData(e"(1+)",2)];
    [InlineData(e"*1",2)];
    [InlineData(e"\"A\"+1",13)];
    [InlineData(e"32768 AND 1",6)];
    PUBLIC METHOD FunctionAndOperandErrors(source AS STRING, expected AS INT) AS VOID
        VAR parser := BasicParser{BasicLexer.Tokenize(source),BasicVariables{},0}
        Assert.Equal(expected,Assert.Throws<BasicRuntimeException>({ => parser:Expression(1) }):Code)
    END METHOD

    [Theory];
    [InlineData(e"2+3*4",14.0)];
    [InlineData(e"(2+3)*4",20.0)];
    [InlineData(e"2^3^2",64.0)];
    [InlineData(e"2^+3^2",64.0)];
    [InlineData(e"2^++3^2",64.0)];
    [InlineData(e"-+2^2",-4.0)];
    [InlineData(e"-&H10",-16.0)];
    [InlineData(e"+&O10",8.0)];
    [InlineData(e"10-3-2",5.0)];
    [InlineData(e"8/4/2",1.0)];
    [InlineData(e"-2^2",-4.0)];
    [InlineData(e"2^-2",0.25)];
    [InlineData(e"+2+ +3",5.0)];
    [InlineData(e"-7\\3",-2.0)];
    [InlineData(e"-7 MOD 3",-1.0)];
    [InlineData(e"7 MOD -3",1.0)];
    [InlineData(e"-32768\\-1",32768.0)];
    [InlineData(e"0 MOD 0",0.0)];
    [InlineData(e"2=2",-1.0)];
    [InlineData(e"2<>2",0.0)];
    [InlineData(e"2><3",-1.0)];
    [InlineData(e"2<3",-1.0)];
    [InlineData(e"2<=2",-1.0)];
    [InlineData(e"2=<2",-1.0)];
    [InlineData(e"2>3",0.0)];
    [InlineData(e"2>=2",-1.0)];
    [InlineData(e"2=>2",-1.0)];
    [InlineData(e"NOT 0",-1.0)];
    [InlineData(e"6 AND 3",2.0)];
    [InlineData(e"6 OR 3",7.0)];
    [InlineData(e"6 XOR 3",5.0)];
    [InlineData(e"6 EQV 3",-6.0)];
    [InlineData(e"6 IMP 3",-5.0)];
    [InlineData(e"1 IMP 0",-2.0)];
    [InlineData(e"NOT 2=2",0.0)];
    [InlineData(e"\"A\"+\"B\"=\"AB\"",-1.0)];
    [InlineData(e"CHR$(128)>CHR$(127)",-1.0)];
    PUBLIC METHOD OperatorFormsAndPrecedence(source AS STRING, expected AS REAL8) AS VOID
        Assert.Equal(expected,Evaluate(source):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD PackedValuesHaveExactReferenceBytes() AS VOID
        Assert.Equal(<BYTE>{0,128},BasicText.Encode(Evaluate("MKI$(&H8000)"):StringValue()))
        Assert.Equal(<BYTE>{0,0,192,129},BasicText.Encode(Evaluate("MKS$(-1.5)"):StringValue()))
        Assert.Equal(<BYTE>{0,0,0,0,0,0,192,129},BasicText.Encode(Evaluate("MKD$(-1.5#)"):StringValue()))
    END METHOD

    [Fact];
    PUBLIC METHOD StringIdentityOperationsKeepDescriptorsAndTemporaryStorage() AS VOID
        // GWEVAL EVAL/DOMIN and MATH1 VABS, with the later INT reference.
        VAR vars := BasicVariables{}
        vars:SetValue("A$",BasicValue{String{'A',32}})
        VAR original := vars:GetValue("A$")
        VAR available := vars:FreeMemory(FALSE)
        FOREACH source AS STRING IN <STRING>{"ABS(A$)","INT(A$)","-A$","+A$"}
            VAR parser := BasicParser{BasicLexer.Tokenize(source),vars,0}
            VAR result := parser:Expression(1)
            Assert.Equal(original:Text,result:Text)
            Assert.Equal(original:StringDescriptorAddress,result:StringDescriptorAddress)
            Assert.Equal(available,vars:FreeMemory(FALSE))
        NEXT
        VAR temporaryParser := BasicParser{BasicLexer.Tokenize("ABS(INT(-STRING$(16,66)))"),vars,0}
        VAR temporary := temporaryParser:Expression(1)
        Assert.Equal(String{'B',16},temporary:Text)
        Assert.Equal(available-16,vars:FreeMemory(FALSE))
        vars:ReleaseTemporary(temporary)
        Assert.Equal(available,vars:FreeMemory(FALSE))
    END METHOD

    [Theory];
    [InlineData("32768 AND",6)];
    [InlineData("32768 OR",6)];
    [InlineData("32768 XOR",6)];
    [InlineData("32768 EQV",6)];
    [InlineData("32768 IMP",6)];
    [InlineData("32768 MOD",6)];
    [InlineData("32768 \",6)];
    [InlineData(e"\"X\" -",13)];
    [InlineData(e"\"X\" *",13)];
    [InlineData(e"\"X\" /",13)];
    [InlineData(e"\"X\" ^",13)];
    PUBLIC METHOD InvalidLeftOperandPrecedesRightEvaluation(source AS STRING, errorCode AS INT) AS VOID
        // GWEVAL ANDORD, NUMREL and EXPSTK check the left operand before LPOPER.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH line AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 Z=RND(-1)",;
            "30 WRITE "+source+" RND(1)","40 WRITE RND(0)=Z:END","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(line,cancel),line)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR expected := errorCode:ToString()+",30"+Environment.NewLine+"-1"+Environment.NewLine
        Assert.Equal(expected,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD IntegerCoercionAndStringOperatorErrorsHaveOriginalOrder() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH line AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 WRITE 32768 AND (1/0)",;
            e"30 WRITE \"X\"*(1/0)",e"40 WRITE \"X\"+(1/0)",e"50 WRITE \"X\"=(1/0)",;
            "60 WRITE 0 AND (1/0)","70 END","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(line,cancel),line)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("6,20",nl,"13,30",nl,"11,40",nl,"11,50",nl,"11,60",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ExtraArgumentsAreRejectedBeforeEvaluation() AS VOID
        VAR output := StringWriter{}
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output}}
        Assert.False(session:SubmitLine("PRINT ABS(1,1/0)",CancellationToken.None))
        Assert.Contains("Syntax error",output:ToString())
        Assert.DoesNotContain("Division by zero",output:ToString())
        output:GetStringBuilder():Clear()
        Assert.False(session:SubmitLine(e"PRINT INSTR(0,STR$(1/0),\"A\")",CancellationToken.None))
        Assert.Contains("Illegal function call",output:ToString())
        Assert.DoesNotContain("Division by zero",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RandomizePromptRetriesInvalidTextAndReportsOverflow() AS VOID
        VAR output := StringWriter{}
        VAR random := BasicSession{BasicTextTerminal{StringReader{e"INVALID\n-&H10\n123\n"},output}}
        Assert.True(random:SubmitLine("RANDOMIZE",CancellationToken.None))
        // Two advances of the MATH1 recurrence, starting with 007B52h.
        Assert.True(random:SubmitLine("IF MKS$(RND)<>CHR$(92)+CHR$(52)+CHR$(125)+CHR$(128) THEN ERROR 5",CancellationToken.None))
        VAR overflowOutput := StringWriter{}
        VAR overflowSession := BasicSession{BasicTextTerminal{StringReader{"32768"},overflowOutput}}
        Assert.False(overflowSession:SubmitLine("RANDOMIZE",CancellationToken.None))
        Assert.Contains("Overflow",overflowOutput:ToString())
        Assert.DoesNotContain("Input past end",overflowOutput:ToString())
    END METHOD
END CLASS
