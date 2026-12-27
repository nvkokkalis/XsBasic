USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS PrinterTests
    [Fact];
    PUBLIC METHOD LprintAndLposShareColumnAndFinishPartialLineAtReady() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},printers}
        Assert.True(session:SubmitLine(e"LPRINT \"A\";:LPRINT \"B\";:WRITE LPOS(0),LPOS(1)",CancellationToken.None))
        Assert.Equal(e"AB\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
        Assert.Equal("3,3"+Environment.NewLine,output:ToString())
        Assert.True(session:SubmitLine("WRITE LPOS(1),LPOS(2),LPOS(3)",CancellationToken.None))
        Assert.EndsWith("1,1,1"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD PrinterWidthWrapsAndCommaZonesWorkBelowFourteenColumns() AS VOID
        VAR printers := BasicPrinters{}
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},printers}
        Assert.True(session:SubmitLine(e"WIDTH LPRINT 5:LPRINT \"ABCDEFG\":LPRINT \"A\",\"B\"",CancellationToken.None))
        Assert.Equal(e"ABCDE\r\nFG\r\nA    \r\n     \r\n    B\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
        Assert.True(session:SubmitLine(e"WIDTH \"LPT2:\",12:WIDTH \"SCRN:\",40",CancellationToken.None))
        Assert.Equal(12,printers:GetPort(2):Width)
        Assert.False(session:SubmitLine("WIDTH LPRINT 0",CancellationToken.None))
        Assert.Equal(5,printers:GetPort(1):Width)
    END METHOD

    [Fact];
    PUBLIC METHOD LlistUsesSharedListingAndLcopyIsReferenceNoOp() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR output := StringWriter{}
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},printers}
        Assert.True(session:SubmitLine(e"10 PRINT \"HELLO\"",CancellationToken.None))
        Assert.True(session:SubmitLine("20 END",CancellationToken.None))
        Assert.True(session:SubmitLine("LLIST 10-20:PRINT 999",CancellationToken.None))
        Assert.True(session:SubmitLine("LCOPY 0",CancellationToken.None))
        Assert.Equal("",output:ToString())
        Assert.Equal(e"10 PRINT \"HELLO\"\r\n20 END\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
        Assert.False(session:SubmitLine("LCOPY 256",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD PrinterStreamUsesCp437CrLfAndFormattedOutput() AS VOID
        USING VAR spool := MemoryStream{}
        VAR printers := BasicPrinters{spool}
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},printers}
        Assert.True(session:SubmitLine(e"LPRINT USING \"##.##\";1.25:LPRINT CHR$(13);CHR$(10);CHR$(12);CHR$(130);",CancellationToken.None))
        Assert.Equal(<BYTE>{32,49,46,50,53,13,10,13,10,12,130,13,10},spool:ToArray())
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryPrinterAndRandomInfiniteWidthPreserveTheirByteModes() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},printers}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"OPEN \"LPT1:BIN\" FOR OUTPUT AS 1:PRINT #1,CHR$(0)+CHR$(13)+CHR$(10)+CHR$(130);:CLOSE 1",cancel))
        Assert.Equal(<BYTE>{0,13,10,130},printers:GetPort(1):GetBytes())
        Assert.Equal(1,printers:GetPort(1):Position)
        Assert.True(session:SubmitLine(e"OPEN \"LPT2:\" AS 1:WIDTH #1,255:PRINT #1,\"A\":CLOSE",cancel))
        Assert.Equal(<BYTE>{65,13},printers:GetPort(2):GetBytes())
        Assert.True(session:SubmitLine(e"LPRINT TAB(5);\"X\"",cancel))
        Assert.Equal(<BYTE>{0,13,10,130,32,32,32,32,88,13,10},printers:GetPort(1):GetBytes())
        Assert.False(session:SubmitLine(e"OPEN \"LPT1:INVALID\" FOR OUTPUT AS 1",cancel))
        Assert.True(session:SubmitLine("IF ERR<>64 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD PrinterHotkeysEchoOutputAndCopyVisibleScreenWithoutLeakingKeys() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR printers := BasicPrinters{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        VAR session := BasicSession{terminal,printers}
        keyboard:PostAction(BasicKeyboardAction.TogglePrinterEcho)
        Assert.True(session:SubmitLine(e"PRINT \"ECHO\"",CancellationToken.None))
        keyboard:PostAction(BasicKeyboardAction.TogglePrinterEcho)
        Assert.True(session:SubmitLine(e"PRINT \"NO ECHO\"",CancellationToken.None))
        Assert.Equal(e"ECHO\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
        Assert.True(session:SubmitLine(e"WIDTH 40:CLS:KEY OFF:PRINT \"PAGE\";",CancellationToken.None))
        keyboard:PostAction(BasicKeyboardAction.PrintScreen)
        Assert.True(session:SubmitLine("A$=INKEY$:WRITE LEN(A$)",CancellationToken.None))
        VAR printed := BasicText.Decode(printers:GetPort(1):GetBytes())
        Assert.StartsWith(e"ECHO\r\nPAGE"+String{' ',36}+e"\r\n",printed)
        Assert.Equal(6+25*42,printed:Length)
        Assert.EndsWith("0"+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
