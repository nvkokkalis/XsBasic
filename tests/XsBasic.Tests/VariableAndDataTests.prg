USING System
USING System.Globalization
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS VariableAndDataTests
    [Fact];
    PUBLIC METHOD DefaultTypesAndExplicitSuffixes() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("DEFINT A-C:A=2.5:A!=6.5:PRINT A;A!",CancellationToken.None))
        Assert.Equal(" 3  6.5 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ArraysHaveSeparateScalarStorageAndImplicitDimensions() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("A%=7:DIM A%(2,3):A%(2,3)=5:B%(10)=9:PRINT A%;A%(2,3);B%(10)",CancellationToken.None))
        Assert.Equal(" 7  5  9 "+Environment.NewLine,output:ToString())
        Assert.False(session:SubmitLine("PRINT A%(3,3)",CancellationToken.None))
        Assert.Contains("Subscript out of range",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD OptionBaseEraseAndSwap() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("OPTION BASE 1:DIM A%(2):A%(1)=7:B%=9:SWAP A%(1),B%:PRINT A%(1);B%",CancellationToken.None))
        Assert.False(session:SubmitLine("PRINT A%(0)",CancellationToken.None))
        Assert.True(session:SubmitLine("ERASE A%:DIM A%(3):PRINT A%(1)",CancellationToken.None))
        Assert.Contains(" 9  7 "+Environment.NewLine,output:ToString())
        Assert.EndsWith(" 0 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ArrayCopiesPreserveRawIntegerAndMbfBytes() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        // DSKCOM CV/MK and GWMAIN LET copy the bytes of a same-type value.
        Assert.True(session:SubmitLine("DIM A!(1,1),B#(1),I%(1):Z$=CHR$(255)+CHR$(23)+CHR$(128)+CHR$(0)",cancellation))
        Assert.True(session:SubmitLine("A!(1,0)=CVS(Z$):N!=A!(1,0):B#(1)=CVD(Z$+Z$):I%(1)=CVI(Z$)",cancellation))
        Assert.True(session:SubmitLine("SWAP N!,A!(0,1):PRINT A!(1,0)=0;MKS$(A!(0,1))=Z$;MKD$(B#(1))=Z$+Z$;I%(1)",cancellation))
        Assert.Equal("-1 -1 -1  6143 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD CompletedAssignmentsSurviveInvalidStatementTerminators() AS VOID
        // GWMAIN LETCN2, BIMISC SWAP, DSKCOM COPLOP and BISTRS MID$LP
        // finish the mutation before returning to NEWSTT/GONZER.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
            e"20 A%=1:A$=\"OLD\":B%=3:C%=4",e"30 LET A%=7 \"X\"",;
            e"40 A$=\"NEW\" 123",e"50 LSET A$=\"Q\" 123",;
            e"60 RSET A$=\"R\" 123",e"70 MID$(A$,2,1)=\"X\" 123",;
            "80 SWAP B%,C% 123",e"90 LET A%=\"BAD\" 123",;
            "100 WRITE A%,A$,B%,C%:END","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("2,30",nl,"2,40",nl,"2,50",nl,"2,60",nl,;
            "2,70",nl,"2,80",nl,"13,90",nl,e"7,\" XR\",4,3",nl),output:ToString())
        Assert.True(session:SubmitLine("ON ERROR GOTO 0",cancel))
        Assert.False(session:SubmitLine("LET A%=9+",cancel))
        Assert.True(session:SubmitLine("IF A%<>7 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"A%=8 \"X\"",cancel))
        Assert.EndsWith("Syntax error"+nl,output:ToString())
        Assert.True(session:SubmitLine("IF A%<>8 OR ERR<>0 OR ERL<>65535 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD SwapAllocatesFirstOperandBeforeScanningSecondOperand() AS VOID
        // SWAP saves the left value and existing ARYTAB before SYNCHR/PTRGET.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("DIM B%(1):B%(1)=9:SWAP A%,B%(ABS(VARPTR(A%)<>0))",cancel))
        Assert.True(session:SubmitLine("IF A%<>9 OR B%(1)<>0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("SWAP U% 123",cancel))
        Assert.True(session:SubmitLine("IF ERR<>0 OR VARPTR(U%)=0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("SWAP U%,V%",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR VARPTR(V%)=0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("SWAP W%,Z$",cancel))
        Assert.True(session:SubmitLine("IF ERR<>13 OR VARPTR(W%)=0 OR VARPTR(Z$)=0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("B%(1)=7",cancel))
        Assert.False(session:SubmitLine("SWAP B%(1),J%",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR B%(1)<>7 OR J%<>0 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD SwapPreservesDescriptorsAcrossCollectionDuringSubscriptEvaluation() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"G$=STRING$(40,90):A$=STRING$(8,65):DIM B$(0):B$(0)=STRING$(8,66):G$=\"\"",cancel))
        Assert.True(session:SubmitLine("P=PEEK(VARPTR(A$)+1)+256!*PEEK(VARPTR(A$)+2)",cancel))
        Assert.True(session:SubmitLine(e"SWAP A$,B$(0*FRE(\"\"))",cancel))
        Assert.True(session:SubmitLine(e"IF A$<>\"BBBBBBBB\" OR B$(0)<>\"AAAAAAAA\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("Q=PEEK(VARPTR(B$(0))+1)+256!*PEEK(VARPTR(B$(0))+2):IF P=Q THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD StringAssignmentsResolveTargetBeforeCheckingItsType() AS VOID
        // PTRGET precedes FRCSTR/CHKSTR in DSKCOM LSETA and BISTRS LHSMID.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.False(session:SubmitLine(e"LSET N%=\"A\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>13 OR VARPTR(N%)=0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"MID$(M%,1)=\"A\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>13 OR VARPTR(M%)=0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DIM Q%(0)",cancel))
        Assert.False(session:SubmitLine(e"RSET Q%(1)=\"B\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD ReadsUnreachableDataAndRestoresByLine() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 DIM A%(2):READ A%(1),B$:RESTORE 40:READ C%:PRINT A%(1);B$;C%:END",CancellationToken.None)
        session:SubmitLine(e"30 DATA 12,\"A:B\"",CancellationToken.None)
        session:SubmitLine("40 DATA -7",CancellationToken.None)
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(" 12 A:B-7 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD BadDataReportsDataLine() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        session:SubmitLine("10 READ A%:END",CancellationToken.None)
        session:SubmitLine("30 DATA NOT A NUMBER",CancellationToken.None)
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal("Syntax error in 30"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DimWithoutSubscriptsDoesNotAllocateScalar() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine("DIM A%:PRINT A%",CancellationToken.None))
        Assert.False(session:SubmitLine("PRINT VARPTR(A%)",CancellationToken.None))
        Assert.Equal(" 0 "+Environment.NewLine+"Illegal function call"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StringAssignmentsCopyLiteralsAndPreserveHeapDescriptors() AS VOID
        // DSKCOM LSET/RSET and BISTRS LHSMID preserve the destination length.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 A$=\"ABCDE\":B$=A$:MID$(A$,2,2)=\"xy\":PRINT A$;B$:END",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        Assert.True(session:SubmitLine("V%=VARPTR(A$):P=PEEK(V%+1)+256*PEEK(V%+2)",cancellation))
        Assert.True(session:SubmitLine(e"RSET A$=\"Q\":PRINT A$:LSET A$=\"uvwxyz\":PRINT A$",cancellation))
        Assert.True(session:SubmitLine(e"MID$(A$,200,0)=\"a\":PRINT P=PEEK(V%+1)+256*PEEK(V%+2)",cancellation))
        Assert.True(session:SubmitLine(e"LSET C$=\"A\":PRINT LEN(C$)",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal("AxyDEABCDE"+nl+"    Q"+nl+"uvwxy"+nl+"-1 "+nl+" 0 "+nl,output:ToString())
        Assert.False(session:SubmitLine(e"MID$(A$,6)=\"x\"",cancellation))
        Assert.EndsWith("Illegal function call"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD MidAssignmentCopiesLiveBytesForwardAcrossOverlappingStrings() AS VOID
        // BISTRS LHSMID detaches literals before evaluating MID$ arguments.
        // MID$LP copies one byte at a time from the live RHS descriptor.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 A$=\"ABCDE\":B$=A$:MID$(A$,2)=A$",cancel))
        Assert.True(session:SubmitLine(e"20 IF A$<>\"AAAAA\" OR B$<>\"ABCDE\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("30 END",cancel))
        Assert.True(session:SubmitLine("RUN",cancel))
        Assert.True(session:SubmitLine(e"A$=\"ABCDE\":MID$(A$,1)=MID$(A$,2):IF A$<>\"BCDEE\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"DIM V$(0):V$(0)=CHR$(130)+CHR$(255)+\"XYZ\":MID$(V$(0),2)=V$(0)",cancel))
        Assert.True(session:SubmitLine("IF V$(0)<>STRING$(5,130) THEN ERROR 5",cancel))
    END METHOD

    [Theory];
    [InlineData("LSET")];
    [InlineData("RSET")];
    PUBLIC METHOD LiteralReplacementReusesLastTemporaryWhenMemoryIsLimited(command AS STRING) AS VOID
        // DSKCOM LSETA/MADESC frees the RHS temporary and reuses its
        // space when the replacement fits without garbage collection.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("10 CLEAR ,5600,512",cancel))
        Assert.True(session:SubmitLine(e"20 A$=\""+String{'Z',100}+e"\"",cancel))
        Assert.True(session:SubmitLine("30 WRITE FRE(0)",cancel))
        Assert.True(session:SubmitLine("40 "+command+" A$=STRING$(100,65)",cancel))
        Assert.True(session:SubmitLine("50 WRITE LEFT$(A$,4),RIGHT$(A$,4):WRITE FRE(0)",cancel))
        Assert.True(session:SubmitLine("60 END",cancel))
        Assert.True(session:SubmitLine("RUN",cancel),output:ToString())
        USING VAR lines := StringReader{output:ToString()}
        VAR before := Int32.Parse(lines:ReadLine() ?? "",CultureInfo.InvariantCulture)
        Assert.InRange(before,100,199)
        Assert.Equal(e"\"AAAA\",\"AAAA\"",lines:ReadLine())
        Assert.Equal(before-100,Int32.Parse(lines:ReadLine() ?? "",CultureInfo.InvariantCulture))
    END METHOD

    [Theory];
    [InlineData("B$",5900,"BBBB")];
    [InlineData(e"LEFT$(B$,50)",5920,"    ")];
    PUBLIC METHOD LiteralReplacementKeepsSourceValidThroughCollection(expression AS STRING, memoryLimit AS INT, tail AS STRING) AS VOID
        // DSKCOM MAKDSC retains a source root when allocating space for
        // a literal replacement requires garbage collection.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("10 CLEAR ,"+memoryLimit:ToString(CultureInfo.InvariantCulture)+",512",cancel))
        Assert.True(session:SubmitLine(e"20 A$=\""+String{'Z',100}+e"\"",cancel))
        Assert.True(session:SubmitLine(e"30 G$=STRING$(200,71):B$=STRING$(100,66):G$=\"\"",cancel))
        Assert.True(session:SubmitLine("40 P=PEEK(VARPTR(B$)+1)+256!*PEEK(VARPTR(B$)+2)",cancel))
        Assert.True(session:SubmitLine("50 WRITE FRE(0)",cancel))
        Assert.True(session:SubmitLine("60 LSET A$="+expression,cancel))
        Assert.True(session:SubmitLine("70 WRITE LEFT$(A$,4),RIGHT$(A$,4),LEFT$(B$,4),P<>(PEEK(VARPTR(B$)+1)+256!*PEEK(VARPTR(B$)+2))",cancel))
        Assert.True(session:SubmitLine("80 END",cancel))
        Assert.True(session:SubmitLine("RUN",cancel),output:ToString())
        USING VAR lines := StringReader{output:ToString()}
        VAR before := Int32.Parse(lines:ReadLine() ?? "",CultureInfo.InvariantCulture)
        Assert.InRange(before,IIF(expression == "B$",0,50),99)
        Assert.Equal(e"\"BBBB\",\""+tail+e"\",\"BBBB\",-1",lines:ReadLine())
    END METHOD

    [Fact];
    PUBLIC METHOD ReadCommitsDataCursorOnlyAfterEntireStatement() AS VOID
        // GWMAIN RESFIN/DATSNE retain prior assignments but report the DATA line
        // and commit DATPTR only once the compound READ finishes.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100:READ A%,B%:END",cancellation))
        Assert.True(session:SubmitLine("20 DATA 7,X",cancellation))
        Assert.True(session:SubmitLine("100 PRINT ERR;ERL;A%:READ C%,D$:PRINT C%;D$:RESUME NEXT",cancellation))
        Assert.True(session:SubmitLine("RUN",cancellation))
        VAR nl := Environment.NewLine
        Assert.Equal(" 2  20  7 "+nl+" 7 X"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ReadAssignsConvertedPrefixesBeforeReportingMalformedData() AS VOID
        // GWMAIN DOASIG stores the result before STRDN2 checks the terminator.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 A%=99:B%=88",;
            "30 READ A%","40 WRITE A%","50 RESTORE 210","60 READ B%","70 WRITE B%",;
            "80 RESTORE 220",e"90 S$=\"OLD\":READ S$","100 WRITE S$","110 RESTORE 230",;
            "120 N%=7:READ N%","130 WRITE N%","140 RESTORE 240:READ H%,O%,D%:WRITE H%,O%,D%",;
            "150 RESTORE 250:V%=9","160 READ V%","170 WRITE V%:END","200 DATA 12X","210 DATA XYZ",;
            e"220 DATA \"NEW\"TAIL","230 DATA -&H10","240 DATA &H10,&O10,-16","250 DATA 40000X",;
            "900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("2,200",nl,"12",nl,"2,210",nl,"0",nl,"2,220",nl,e"\"NEW\"",nl,;
            "2,230",nl,"0",nl,"16,8,-16",nl,"6,160",nl,"9",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FailedDataFieldAssignmentRetainsThePreviousDataCursor() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 A%=99:B%=88",;
            "30 READ A%,B%","40 WRITE A%,B%:END","200 DATA 7,12X",;
            "900 WRITE ERR,ERL:READ C%,D$:WRITE C%,D$:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("2,200",nl,e"7,\"12X\"",nl,"7,12",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD RestoreCompletesBeforeTerminatorAndErrorChecksByteRangeFirst() AS VOID
        // BIMISC RESFIN updates DATPTR before returning to NEWSTT.
        // GWMAIN ERRORS checks GETBYT range, terminator and zero in order.
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900","20 READ A%",;
            e"30 RESTORE 200 \"X\"","40 READ B%:WRITE A%,B%",;
            e"50 RESTORE 999 \"X\"","60 READ C%:WRITE C%",;
            e"70 ERROR 256 \"X\"",e"80 ERROR 0 \"X\"",e"90 ERROR 5 \"X\"",;
            "100 ERROR 5","110 END","200 DATA 11,22","900 WRITE ERR,ERL:RESUME NEXT"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("2,30",nl,"11,11",nl,"8,50",nl,"22",nl,;
            "5,70",nl,"2,80",nl,"2,90",nl,"5,100",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DataUsesDestinationPrecisionAndPhysicalCursorSurvivesRenumber() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine("10 END",cancellation))
        Assert.True(session:SubmitLine(e"20 DATA .1,\"A:B\",3",cancellation))
        Assert.True(session:SubmitLine("READ D#,S$",cancellation))
        Assert.True(session:SubmitLine("RENUM 100,0,10",cancellation))
        Assert.True(session:SubmitLine("READ N%:PRINT MKD$(D#)=MKD$(.1#);S$;N%",cancellation))
        Assert.Equal("-1 A:B 3 "+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
