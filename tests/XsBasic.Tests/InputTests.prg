USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS InputTests
    [Fact];
    PUBLIC METHOD InputRetriesAndAssignsAfterValidation() AS VOID
        // GWMAIN INPUT/VARLOP/SCNVAL: scan type and count before assignments.
        USING VAR input := StringReader{e"2,wrong\n3,4\n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine(e"INPUT \"Values\";A%,B%:PRINT A%;B%",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal("Values? "+nl+"?Redo from start"+nl+"Values? "+nl+" 3  4 "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD InputRejectsSignedRadixFieldsAndAcceptsUnsignedLiterals() AS VOID
        USING VAR input := StringReader{e"2,-&H10\n3,+&O10\n&H10,&O10\n"}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine("INPUT A%,B%:WRITE A%,B%",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal(String.Concat("? ",nl,"?Redo from start",nl,"? ",nl,;
            "?Redo from start",nl,"? ",nl,"16,8",nl),output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD InputPreservesQuotedCommasAndSequentialSubscripts() AS VOID
        USING VAR input := StringReader{e"2,\" a,b \"\n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine(e"INPUT \"Data: \",I%,A$(I%):PRINT A$(2)",CancellationToken.None))
        Assert.Equal("Data: "+Environment.NewLine+" a,b "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD LineInputPreservesWhitespaceAndSeparators() AS VOID
        USING VAR input := StringReader{e"  one, two: three  \n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine(e"LINE INPUT;\"Text: \";A$:PRINT A$",CancellationToken.None))
        Assert.Equal("Text:   one, two: three  "+Environment.NewLine,output:ToString())
    END METHOD

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD LineInputValidatesDestinationBeforeReadingAndAssignsBeforeTerminator(queuedKeyboard AS LOGIC) AS VOID
        // GWMAIN LINE calls QTINP, PTRGET and CHKSTR before SINLIN, then
        // LETCN2 assigns the complete line before NEWSTT checks its end.
        USING VAR input := StringReader{e"FIRST\r\nSECOND\r\n"}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        IF queuedKeyboard
            FOREACH character AS BYTE IN BasicText.Encode(e"FIRST\rSECOND\r")
                keyboard:PostCharacter(character)
            NEXT
        ENDIF
        VAR terminal := IIF(queuedKeyboard,BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}},BasicTextTerminal{input,output})
        USING VAR session := BasicSession{terminal}
        USING VAR cancel := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        Assert.False(session:SubmitLine(e"LINE INPUT \"Number\";N%",cancel:Token))
        Assert.Contains("Number",output:ToString())
        Assert.True(session:SubmitLine("IF ERR<>13 OR VARPTR(N%)=0 THEN ERROR 5",cancel:Token))
        Assert.True(session:SubmitLine("DIM A$(0)",cancel:Token))
        Assert.False(session:SubmitLine(e"LINE INPUT \"Array\";A$(1)",cancel:Token))
        Assert.Contains("Array",output:ToString())
        Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel:Token))
        Assert.False(session:SubmitLine("LINE INPUT M$(0,0,0,0,0)",cancel:Token))
        Assert.True(session:SubmitLine("IF ERR<>7 THEN ERROR 5",cancel:Token))
        Assert.True(session:SubmitLine(e"LINE INPUT B$:IF B$<>\"FIRST\" THEN ERROR 5",cancel:Token))
        Assert.False(session:SubmitLine("LINE INPUT C$ 123",cancel:Token))
        Assert.True(session:SubmitLine(e"IF C$<>\"SECOND\" OR ERR<>0 THEN ERROR 5",cancel:Token))
    END METHOD

    [Fact];
    PUBLIC METHOD LineInputRetainsCompletedLineAfterTrappedSyntaxError() AS VOID
        USING VAR input := StringReader{e"FIRST\nSECOND\n"}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{input,output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("10 ON ERROR GOTO 100",cancel))
        Assert.True(session:SubmitLine("20 LINE INPUT A$ 123",cancel))
        Assert.True(session:SubmitLine("30 LINE INPUT B$:WRITE A$,B$:END",cancel))
        Assert.True(session:SubmitLine("100 WRITE ERR,ERL:RESUME NEXT",cancel))
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal(nl+"2,20"+nl+nl+e"\"FIRST\",\"SECOND\""+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FailedInputDoesNotAssignValues() AS VOID
        USING VAR input := StringReader{e"2,no\n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine("A%=7",CancellationToken.None))
        Assert.False(session:SubmitLine("INPUT A%,B%",CancellationToken.None))
        Assert.True(session:SubmitLine("PRINT A%",CancellationToken.None))
        Assert.EndsWith(" 7 "+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DoubleInputUsesFindblAndQuotedFieldsRequireAValidTerminator() AS VOID
        USING VAR input := StringReader{e".1,\"a\"x\n.1,  \" a,b \"  \n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine("INPUT D#,A$:PRINT MKD$(D#)=MKD$(.1#);A$",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal("? "+nl+"?Redo from start"+nl+"? "+nl+"-1  a,b "+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD UnclosedQuotedInputRetainsTrailingSpaces() AS VOID
        USING VAR input := StringReader{e"\"a  \n"}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{input,output}
        Assert.True(session:SubmitLine("INPUT A$:PRINT LEN(A$)",CancellationToken.None))
        Assert.Equal("? "+Environment.NewLine+" 3 "+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
