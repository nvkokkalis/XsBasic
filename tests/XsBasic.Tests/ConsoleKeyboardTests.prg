USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
USING XsBasic.Cli
NAMESPACE XsBasic.Tests

PUBLIC CLASS ConsoleKeyboardTests
    PRIVATE STATIC METHOD KeyRecord(virtualKey AS WORD, scan AS WORD, state AS DWORD, character := 0 AS WORD, down := TRUE AS LOGIC, repetitions := 1 AS WORD) AS BasicConsoleInputRecord
        VAR inputRecord := BasicConsoleInputRecord{}
        inputRecord:EventType := 1
        inputRecord:KeyDown := IIF(down,1,0)
        inputRecord:RepeatCount := repetitions
        inputRecord:VirtualKey := virtualKey
        inputRecord:ScanCode := scan
        inputRecord:UnicodeCharacter := character
        inputRecord:ControlState := state
        RETURN inputRecord
    END METHOD

    [Theory];
    [InlineData(0x13,0x45,0,0)];
    [InlineData(0x90,0x45,8,0)];
    [InlineData(0x53,0x1F,8,19)];
    PUBLIC METHOD PhysicalConsolePauseConsumesResumeKey(virtualKey AS INT, scan AS INT, state AS INT, character AS INT) AS VOID
        // GIOKYB CNTCCN waits for a non-pause key and consumes it.
        USING VAR keyboard := BasicConsoleKeyboard{}
        keyboard:PostRecord(KeyRecord((WORD)virtualKey,(WORD)scan,(DWORD)state,(WORD)character,TRUE,3))
        Assert.True(keyboard:Queue:IsPaused)
        keyboard:PostRecord(KeyRecord((WORD)virtualKey,(WORD)scan,(DWORD)state,(WORD)character))
        keyboard:PostRecord(KeyRecord((WORD)virtualKey,(WORD)scan,0,0,FALSE))
        keyboard:PostRecord(KeyRecord(0x11,0x1D,0,0,FALSE))
        Assert.True(keyboard:Queue:IsPaused)
        keyboard:PostRecord(KeyRecord(0x41,0x1E,0,65))
        Assert.False(keyboard:Queue:IsPaused)
        keyboard:PostRecord(KeyRecord(0x42,0x30,0,66,TRUE,3))
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        Assert.Equal("BBB",terminal:ReadFixed(3,CancellationToken.None))
        Assert.Equal("",terminal:Inkey(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD ConsoleCancellationKeyRemainsAvailableWhilePaused() AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        keyboard:PostRecord(KeyRecord(0x13,0x45,0))
        Assert.True(keyboard:Queue:IsPaused)
        keyboard:PostRecord(KeyRecord(0x43,0x2E,8,3))
        Assert.False(keyboard:Queue:IsPaused)
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        Assert.Equal(BasicText.Decode(<BYTE>{3}),terminal:Inkey(CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD PhysicalConsolePrinterControlsFireOnceAndKeepKeysOutOfInput() AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        USING VAR output := StringWriter{}
        VAR printers := BasicPrinters{}
        VAR terminal := BasicTextTerminal{keyboard:Queue,output,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal,printers}
        VAR cancellation := CancellationToken.None
        // Windows may supply both Print Screen records or only the release.
        keyboard:PostRecord(KeyRecord(0x2C,0x37,8,0,TRUE,3))
        keyboard:PostRecord(KeyRecord(0x2C,0x37,8))
        keyboard:PostRecord(KeyRecord(0x2C,0x37,8,0,FALSE))
        Assert.True(session:SubmitLine(e"PRINT \"ECHO\"",cancellation))
        keyboard:PostRecord(KeyRecord(0x2C,0x37,8,0,FALSE))
        Assert.True(session:SubmitLine(e"PRINT \"NO ECHO\"",cancellation))
        Assert.Equal(e"ECHO\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
        Assert.True(session:SubmitLine(e"WIDTH 40:CLS:KEY OFF:PRINT \"PAGE\";",cancellation))
        keyboard:PostRecord(KeyRecord(0x2C,0x37,16))
        keyboard:PostRecord(KeyRecord(0x2C,0x37,16,0,FALSE))
        Assert.True(session:SubmitLine("A$=INKEY$:WRITE LEN(A$)",cancellation))
        VAR printed := BasicText.Decode(printers:GetPort(1):GetBytes())
        Assert.StartsWith(e"ECHO\r\nPAGE"+String{' ',36}+e"\r\n",printed)
        Assert.Equal(6+25*42,printed:Length)
        Assert.EndsWith("0"+Environment.NewLine,output:ToString())
        Assert.Equal("",terminal:Inkey(cancellation))
    END METHOD
END CLASS
