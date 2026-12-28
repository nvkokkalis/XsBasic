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

    PRIVATE STATIC METHOD AltDigits(keyboard AS BasicConsoleKeyboard, digits AS STRING, numLock AS LOGIC) AS VOID
        VAR state := (DWORD)IIF(numLock,34,2)
        VAR navigation := <WORD>{0x2D,0x23,0x28,0x22,0x25,0x0C,0x27,0x24,0x26,0x21}
        keyboard:PostRecord(KeyRecord(0x12,0x38,state))
        FOREACH character AS CHAR IN digits
            VAR digit := (INT)character-(INT)'0'
            VAR scan := BasicKeyMap.PhysicalScanCode(0x60+digit)
            VAR virtualKey := (WORD)IIF(numLock,0x60+digit,navigation[digit])
            keyboard:PostRecord(KeyRecord(virtualKey,scan,state))
            keyboard:PostRecord(KeyRecord(virtualKey,scan,state,0,FALSE))
        NEXT
    END METHOD

    [Theory];
    [InlineData(737,128,225,"128")];
    [InlineData(851,164,155,"164")];
    [InlineData(869,164,155,"164")];
    [InlineData(1253,193,220,"193")];
    PUBLIC METHOD GreekConsoleKeysUseSelectedBytes(number AS INT, capital AS INT, accented AS INT, digits AS STRING) AS VOID
        VAR page := BasicCodePage.Get(number)
        USING VAR keyboard := BasicConsoleKeyboard{page}
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{},BasicVideoProfile.Ega,page}
        VAR cancel := CancellationToken.None
        keyboard:PostRecord(KeyRecord(0x41,0x1E,16,0x0391))
        Assert.Equal(<BYTE>{(BYTE)capital},page:Encode(terminal:Inkey(cancel)))
        keyboard:PostRecord(KeyRecord(0x41,0x1E,9,0x03AC))
        Assert.Equal(<BYTE>{(BYTE)accented},page:Encode(terminal:Inkey(cancel)))
        AltDigits(keyboard,digits,TRUE)
        keyboard:PostRecord(KeyRecord(0x12,0x38,32,0x00C7,FALSE))
        Assert.Equal(<BYTE>{(BYTE)capital},page:Encode(terminal:Inkey(cancel)))
        keyboard:PostRecord(KeyRecord(0x12,0x38,32,0x03AC,FALSE))
        Assert.Equal(<BYTE>{(BYTE)accented},page:Encode(terminal:Inkey(cancel)))
        keyboard:PostRecord(KeyRecord(0x41,0x1E,0,0x4E00))
        Assert.Equal("",terminal:Inkey(cancel))
    END METHOD

    [Theory];
    [InlineData("130",130,TRUE)];
    [InlineData("255",255,FALSE)];
    [InlineData("65",65,FALSE)];
    [InlineData("256",0,TRUE)];
    [InlineData("257",1,TRUE)];
    PUBLIC METHOD AltKeypadDecimalUsesCp437InsteadOfHostComposition(digits AS STRING, expected AS INT, numLock AS LOGIC) AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        VAR cancellation := CancellationToken.None
        AltDigits(keyboard,digits,numLock)
        Assert.Equal("",terminal:Inkey(cancellation))
        // A Windows-composed character may accompany the Alt release.
        // The physical digits determine the CP437 byte, even when the
        // Unicode result on the host's code page differs.
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,0x03B1,FALSE))
        VAR actual := terminal:Inkey(cancellation)
        Assert.Equal(IIF(expected == 0,"",BasicText.Decode(<BYTE>{(BYTE)expected})),actual)
        keyboard:PostRecord(KeyRecord(0x5A,0x2C,0,90))
        Assert.Equal("Z",terminal:Inkey(cancellation))
        Assert.Equal("",terminal:Inkey(cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD AltDecimalPreservesPhysicalMetadataAndNumericRepeatCounts() AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal}
        VAR cancellation := CancellationToken.None
        keyboard:PostRecord(KeyRecord(0x12,0x38,2))
        keyboard:PostRecord(KeyRecord(0x61,0x4F,2,0,TRUE,3))
        Assert.True(session:SubmitLine("DEF SEG=0:IF (PEEK(&H417) AND 8)<>8 THEN ERROR 5",cancellation))
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,0,FALSE))
        Assert.True(session:SubmitLine("IF (PEEK(&H417) AND 8)<>0 OR INP(&H60)<>&HB8 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine("IF PEEK(&H400+PEEK(&H41A))<>111 OR PEEK(&H401+PEEK(&H41A))<>0 THEN ERROR 5",cancellation))
        Assert.Equal("o",terminal:ReadFixed(1,cancellation))
        Assert.Equal("",terminal:Inkey(cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD AltDecimalInputReachesEditorAndComposedOnlyConsoleRecords() AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        VAR cancellation := CancellationToken.None
        AltDigits(keyboard,"130",TRUE)
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,233,FALSE))
        keyboard:PostRecord(KeyRecord(13,0x1C,0,13))
        Assert.Equal(BasicText.Decode(<BYTE>{130}),terminal:ReadCommandLine(cancellation))
        // A console host can supply Alt's composed release without digits.
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,233,FALSE))
        Assert.Equal(BasicText.Decode(<BYTE>{130}),terminal:ReadFixed(1,cancellation))
        Assert.Equal("",terminal:Inkey(cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD AltDecimalDoesNotCaptureTopRowEnhancedKeysOrAltGr() AS VOID
        USING VAR keyboard := BasicConsoleKeyboard{}
        VAR terminal := BasicTextTerminal{keyboard:Queue,TextWriter.Null,BasicDisplayPublisher{}}
        VAR cancellation := CancellationToken.None
        AltDigits(keyboard,"13",TRUE)
        keyboard:PostRecord(KeyRecord(0x50,0x19,2))
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,233,FALSE))
        Assert.Equal(BasicText.Decode(<BYTE>{0,0x19}),terminal:Inkey(cancellation))
        Assert.Equal("",terminal:Inkey(cancellation))
        keyboard:PostRecord(KeyRecord(0x31,0x02,2))
        keyboard:PostRecord(KeyRecord(0x24,0x47,258))
        keyboard:PostRecord(KeyRecord(0x61,0x4F,10,64))
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,0,FALSE))
        Assert.Equal(BasicText.Decode(<BYTE>{0,0x78}),terminal:Inkey(cancellation))
        Assert.Equal("@",terminal:Inkey(cancellation))
        Assert.Equal("",terminal:Inkey(cancellation))
        AltDigits(keyboard,"13",TRUE)
        keyboard:DiscardPending()
        keyboard:PostRecord(KeyRecord(0x12,0x38,0,0,FALSE))
        Assert.Equal("",terminal:Inkey(cancellation))
    END METHOD
END CLASS
