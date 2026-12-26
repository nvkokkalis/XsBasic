USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS PrintTests
    [Fact];
    PUBLIC METHOD CommaZonesWrapAtLastCompleteZone() AS VOID
        // GIO86.ASM COMPRT and reference PRINT separator table.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT \"A\",\"B\",\"C\",\"D\",\"E\",\"F\"",CancellationToken.None))
        VAR expected := "A"+String{' ',13}+"B"+String{' ',13}+"C"+String{' ',13}+"D"+String{' ',13}+"E"+Environment.NewLine+"F"+Environment.NewLine
        Assert.Equal(expected,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD TabAndSpcSuppressNewlineAndUseWidthModulo() AS VOID
        // GIO86.ASM TABER subtracts one from positive TAB arguments before modulo.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT TAB(5);\"X\";SPC(82)",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT TAB(3);\"Y\"",CancellationToken.None))
        Assert.Equal("    X  "+Environment.NewLine+"  Y"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NumericBlankDoesNotSkipCommaZone() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT \"12345678901\";1,\"X\"",CancellationToken.None))
        Assert.Equal("12345678901 1 X"+Environment.NewLine,output:ToString())
    END METHOD
    [Fact];
    PUBLIC METHOD WriteUsesMachineReadableSeparatorsAndQuotes() AS VOID
        // Local reference WRITE: commas, quoted strings, no numeric padding.
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"WRITE \"A,B\";1,-2,.5:WRITE",CancellationToken.None))
        Assert.Equal(e"\"A,B\",1,-2,.5"+Environment.NewLine+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
