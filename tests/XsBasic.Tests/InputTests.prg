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
