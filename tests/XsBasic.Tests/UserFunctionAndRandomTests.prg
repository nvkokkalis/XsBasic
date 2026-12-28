USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS UserFunctionAndRandomTests
    [Fact];
    PUBLIC METHOD DefaultSequenceAndRepeatAreDeterministic() AS VOID
        VAR generator := BasicRandom{}
        VAR one := BasicValue{1,'%'}
        VAR zero := BasicValue{0,'%'}
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(one):Numeric())
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(zero):Numeric())
        Assert.Equal(10936412.0/16777216.0,generator:NextValue(one):Numeric())
        generator:Reset()
        Assert.Equal(2035917.0/16777216.0,generator:NextValue(one):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD NegativeSeedUsesMantissaAndRandomizeUsesHighWord() AS VOID
        VAR generator := BasicRandom{}
        Assert.Equal(10919619.0/16777216.0,generator:NextValue(BasicValue{-1,'%'}):Numeric())
        Assert.Equal(10919619.0/16777216.0,generator:NextValue(BasicValue{-2,'%'}):Numeric())
        generator:Reset()
        generator:Randomize(BasicValue{1234,'%'})
        Assert.Equal(15462349.0/16777216.0,generator:NextValue(BasicValue{0,'%'}):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD UserFunctionsHaveIsolatedParametersAndGlobalAccess() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 A=100:DEF FNA(A)=A*2:DEF FNB(B)=FNA(B)+A",CancellationToken.None)
        session:SubmitLine("20 DEF FNX%(N%)=N%*3:PRINT FNB(3);A;FNX%(2)",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 106  100  6 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD UndefinedAndRecursiveFunctionsProduceBasicErrors() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("PRINT FNA(1)",CancellationToken.None))
        Assert.False(session:SubmitLine("DEF FNA(X)=X",CancellationToken.None))
        session:SubmitLine("10 DEF FNA(X)=FNA(X):PRINT FNA(1)",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("Undefined user function"+Environment.NewLine+"Illegal direct"+Environment.NewLine+"Out of memory in 10"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FunctionEntriesAndDummyVariablesUseTheGuestScalarTable() AS VOID
        // GWEVAL GETFNM/DEFNC3 mark the first name byte, store a two-byte
        // formal-list pointer and allocate each dummy variable through PTRGET.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 DEF FNQ%(N%)=N%+1:END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("P%=VARPTR(N%)-6:T%=PEEK(P%)+256*PEEK(P%+1)",cancellation))
        Assert.True(session:SubmitLine("PRINT PEEK(P%-4);PEEK(P%-3);PEEK(T%);N%;FNQ%(1)",cancellation))
        Assert.True(session:SubmitLine("RENUM 100",cancellation))
        Assert.True(session:SubmitLine("PRINT FNQ%(1)",cancellation))
        Assert.True(session:SubmitLine("POKE P%,0:POKE P%+1,0",cancellation))
        Assert.False(session:SubmitLine("PRINT FNQ%(1)",cancellation))
        Assert.True(session:SubmitLine("POKE P%,T% MOD 256:POKE P%+1,T%\256:POKE T%+8,&H13",cancellation))
        Assert.True(session:SubmitLine("PRINT FNQ%(1)",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 2  209  40  0  2 "+nl+" 2 "+nl+"Undefined user function"+nl+" 3 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FunctionDefinitionDefersBodySyntaxAndReturnTypeChecking() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 DEF FNQ%(N%) N%:DEF FNS%= \"TEXT\":PRINT \"defined\":END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.False(session:SubmitLine("PRINT FNQ%(1)",cancellation))
        Assert.False(session:SubmitLine("PRINT FNS%",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("defined"+nl+"Syntax error"+nl+"Type mismatch"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NestedParameterScopesAreByteBackedAndUseCallerArguments() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 A%=9:DEF FNP%(A%)=VARPTR(A%):DEF FNG%(A%)=PEEK(VARPTR(A%))+256*PEEK(VARPTR(A%)+1)",cancellation))
        Assert.True(session:SubmitLine("20 DEF FNF%(A%,B%)=FNG%(A%)+A%+B%:DEF FND%(A%,A%)=A%:END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("PRINT FNP%(1)<>VARPTR(A%);FNF%(123,A%);FND%(1,2);A%",cancellation))
        Assert.Equal("-1  255  2  9 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD GarbageCollectionPreservesSavedAndActiveStringParameters() AS VOID
        // BISTRS GARBA2 traverses active/building parameter tables and the
        // PRMSTK chain. A projection result must outlive its parameter scope.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 DEF FNG$(S$)=LEFT$(S$,LEN(S$)+(FRE(\"\")=0))",cancellation))
        Assert.True(session:SubmitLine("20 DEF FNF$(T$,U$)=FNG$(T$)+U$+T$:DEF FNP$(V$)=V$:END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine(e"T$=\"global\":A$=FNF$(STRING$(3,65),FNP$(STRING$(2,66))):PRINT A$;T$",cancellation))
        Assert.True(session:SubmitLine(e"PRINT FRE(\"\")>0;A$",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("AAABBAAAglobal"+nl+"-1 AAABBAAA"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FormalTypesAreResolvedAtInvocationAndBlockCapacityIsEnforced() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 DEF FNF%(X)=X:DEF FNL(A#,B#,C#,D#,E#,F#,G#,H#)=H#",cancellation))
        Assert.True(session:SubmitLine("20 DEF FNM(A#,B#,C#,D#,E#,F#,G#,H#,I#)=I#:END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("DEFINT X:X=7:PRINT FNF%(2.5);X;X!;FNL(1,2,3,4,5,6,7,8)",cancellation))
        Assert.False(session:SubmitLine("PRINT FNM(1,2,3,4,5,6,7,8,9)",cancellation))
        Assert.True(session:SubmitLine("PRINT FNF%(1)",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 3  7  0  8 "+nl+"Illegal function call"+nl+" 1 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD UndefinedFunctionDoesNotEvaluateArguments() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.False(session:SubmitLine("PRINT FNU(RND)",cancellation))
        Assert.True(session:SubmitLine("PRINT RND",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("Undefined user function"+nl+" .1213501 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ExplicitRuntimeFunctionDefinitionsRemainCallable() AS VOID
        VAR runtime := BasicRuntime{BasicVariables{}}
        runtime:DefineFunction("Q%",<STRING>{"N%"},BasicLexer.Tokenize("N%+1"))
        VAR arguments := List<BasicValue>{}
        arguments:Add(BasicValue{8,'%'})
        Assert.Equal(9.0,runtime:InvokeFunction("Q%",arguments):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD RunResetsRandomSequence() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 PRINT RND;RND(0)",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        VAR expected := " .1213501  .1213501 "+Environment.NewLine
        Assert.Equal(expected+expected,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RandomizeDoubleIgnoresTheLowFourBytesAndRetainsTheSeedLowByte() AS VOID
        VAR generator := BasicRandom{}
        VAR zero := BasicValue{0,'%'}
        // The later RANDOMIZE reference XORs 8156h with 3412h and keeps
        // the low seed byte 52h. One recurrence gives 2267597.
        VAR first := BasicValue{BasicMbf.FromBytes(<BYTE>{1,2,3,4,0x12,0x34,0x56,0x81})}
        VAR second := BasicValue{BasicMbf.FromBytes(<BYTE>{9,8,7,6,0x12,0x34,0x56,0x81})}
        generator:Randomize(first)
        Assert.Equal(2267597.0/16777216.0,generator:NextValue(zero):Numeric())
        generator:Reset()
        generator:Randomize(second)
        Assert.Equal(2267597.0/16777216.0,generator:NextValue(zero):Numeric())
    END METHOD

    [Fact];
    PUBLIC METHOD RandomizeInstallsExplicitSeedBeforeTerminatorValidation() AS VOID
        // GWMAIN RANDOM/STRNDS installs the seed before returning.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("A=RND(-1):RANDOMIZE 123:B=RND(1)",cancel))
        Assert.True(session:SubmitLine("A=RND(-1)",cancel))
        Assert.False(session:SubmitLine(e"RANDOMIZE 123 \"X\"",cancel))
        Assert.True(session:SubmitLine("C=RND(1):IF B<>C OR ERR<>0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"RANDOMIZE \"BAD\" 123",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
    END METHOD
END CLASS
