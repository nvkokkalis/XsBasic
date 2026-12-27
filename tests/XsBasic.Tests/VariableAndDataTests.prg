USING System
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
END CLASS
