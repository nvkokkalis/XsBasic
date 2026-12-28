USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SequentialFileTests
    PRIVATE STATIC METHOD SetFilename(session AS BasicSession, name AS STRING, filename AS STRING) AS VOID
        Assert.True(session:SubmitLine(name+e"=\""+filename+e"\"",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD UsingFixedBytesAndPartialInputErrorsKeepTheirFileState() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,"F$",filename)
            Assert.True(session:SubmitLine(e"OPEN F$ FOR OUTPUT AS #1:PRINT #1,USING \"##.##\";1.25:PRINT #1,CHR$(0)+CHR$(255);:CLOSE",cancel))
            VAR expected := BasicText.Encode(e" 1.25\r\n"+((CHAR)0):ToString()+BasicText.Decode(<BYTE>{255})+((CHAR)26):ToString())
            Assert.Equal(expected,File.ReadAllBytes(filename))
            Assert.True(session:SubmitLine("OPEN F$ FOR INPUT AS 1:LINE INPUT #1,S$",cancel))
            Assert.True(session:SubmitLine("IF INPUT$(2,#1)<>CHR$(0)+CHR$(255) THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE 1",cancel))
            File.WriteAllBytes(filename,BasicText.Encode("23"+((CHAR)26):ToString()))
            Assert.True(session:SubmitLine("OPEN F$ FOR INPUT AS 1:B%=99",cancel))
            Assert.False(session:SubmitLine("INPUT #1,A%,B%",cancel))
            Assert.True(session:SubmitLine("IF ERR<>62 OR A%<>23 OR B%<>99 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD WriteInputAndLineInputRoundTripCp437Fields() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,"F$",filename)
            Assert.True(session:SubmitLine("OPEN F$ FOR OUTPUT AS #1",cancel))
            Assert.True(session:SubmitLine(e"WRITE #1,\"a,b\",12,CHR$(130)",cancel))
            Assert.True(session:SubmitLine(e"PRINT #1,\"  tail\"+CHR$(10)+\"x\"",cancel))
            Assert.True(session:SubmitLine("CLOSE 1",cancel))
            VAR expected := BasicText.Encode(e"\"a,b\",12,\""+BasicText.Decode(<BYTE>{130})+e"\"\r\n  tail\nx\r\n"+((CHAR)26):ToString())
            Assert.Equal(expected,File.ReadAllBytes(filename))
            Assert.True(session:SubmitLine("OPEN F$ FOR INPUT AS 1:INPUT #1,A$,B%,C$",cancel))
            Assert.True(session:SubmitLine(e"IF A$<>\"a,b\" OR B%<>12 OR ASC(C$)<>130 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"LINE INPUT #1,D$:IF D$<>\"  tail\"+CHR$(10)+\"x\" OR EOF(1)<>-1 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("PRINT INPUT$(1,#1)",cancel))
            Assert.True(session:SubmitLine("IF ERR<>62 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidKeyboardFileInputDestinationsLeaveQueuedCharacters() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        FOREACH character AS BYTE IN BasicText.Encode(e"11,22\r"+((CHAR)26):ToString())
            keyboard:PostCharacter(character)
        NEXT
        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal}
        USING VAR cancel := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        Assert.True(session:SubmitLine(e"OPEN \"KYBD:\" FOR INPUT AS 1:DIM A%(0),S$(0)",cancel:Token))
        Assert.False(session:SubmitLine("INPUT #1,A%(1)",cancel:Token))
        Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel:Token))
        Assert.True(session:SubmitLine("INPUT #1,B%:IF B%<>11 THEN ERROR 5",cancel:Token))
        Assert.False(session:SubmitLine("LINE INPUT #1,S$(1)",cancel:Token))
        Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel:Token))
        Assert.True(session:SubmitLine(e"LINE INPUT #1,T$:IF T$<>\"22\" OR EOF(1)<>-1 THEN ERROR 5",cancel:Token))
        Assert.True(session:SubmitLine("CLOSE",cancel:Token))
    END METHOD

    [Fact];
    PUBLIC METHOD SectorAccountingAppendAndFixedReadsUseTheSameBytes() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,"F$",filename)
            Assert.True(session:SubmitLine("OPEN F$ FOR OUTPUT AS 1:PRINT #1,STRING$(127,65);",cancel))
            Assert.True(session:SubmitLine("IF LOC(1)<>0 OR LOF(1)<>127 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"PRINT #1,\"B\";:IF LOC(1)<>1 OR LOF(1)<>128 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"PRINT #1,\"C\";:CLOSE 1",cancel))
            Assert.Equal(130,File.ReadAllBytes(filename):Length)
            Assert.True(session:SubmitLine("OPEN F$ FOR INPUT AS 1:IF LOC(1)<>1 OR LOF(1)<>130 OR EOF(1)<>0 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"A$=INPUT$(128,#1):IF LEN(A$)<>128 OR RIGHT$(A$,1)<>\"B\" OR LOC(1)<>1 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"IF INPUT$(1,1)<>\"C\" OR LOC(1)<>2 OR EOF(1)<>-1 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"CLOSE 1:OPEN F$ FOR APPEND AS 1:PRINT #1,\"D\";:CLOSE 1",cancel))
            VAR bytes := File.ReadAllBytes(filename)
            Assert.Equal(131,bytes:Length)
            Assert.Equal(<BYTE>{66,67,68,26},bytes[127 .. 131])
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD FileWidthNumericPrefixesAndNestedFixedInput() AS VOID
        VAR source := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        VAR destination := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            File.WriteAllBytes(source,BasicText.Encode(e"12XYZ,bad,\"A,B\"\r\n123456\r\n"+((CHAR)26):ToString()))
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,"F$",source)
            SetFilename(session,"G$",destination)
            Assert.True(session:SubmitLine("OPEN F$ FOR INPUT AS #1:INPUT #1,A%,B%,C$",cancel))
            Assert.True(session:SubmitLine(e"IF A%<>12 OR B%<>0 OR C$<>\"A,B\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("OPEN G$ FOR OUTPUT AS #2:WIDTH #2,5:PRINT #2,INPUT$(6,#1):CLOSE",cancel))
            Assert.Equal(BasicText.Encode(e"12345\r\n6\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(destination))
        FINALLY
            File.Delete(source)
            File.Delete(destination)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD KeyboardScreenPrinterRawConsoleAndNullFilesUseSharedDevices() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        keyboard:Post(BasicKeyStroke{0,75,0})
        keyboard:Post(BasicKeyStroke{0,75,0})
        keyboard:PostCharacter(65)
        keyboard:PostCharacter(13)
        keyboard:PostCharacter(26)
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        VAR printers := BasicPrinters{}
        USING VAR session := BasicSession{terminal,printers,FALSE}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"OPEN \"KYBD:\" FOR INPUT AS 1:IF INPUT$(1,#1)<>CHR$(0) THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"INPUT #1,A$:IF A$<>CHR$(255)+CHR$(29)+\"A\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF EOF(1)<>-1 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("CLOSE 1",cancel))
        Assert.True(session:SubmitLine(e"OPEN \"SCRN:\" FOR OUTPUT AS 1:PRINT #1,\"SCREEN\"",cancel))
        Assert.True(session:SubmitLine(e"OPEN \"LPT2:\" FOR OUTPUT AS 2:WRITE #2,\"PRINTER\",5",cancel))
        Assert.Equal(BasicText.Encode(e"\"PRINTER\",5\r\n"),printers:GetPort(2):GetBytes())
        Assert.True(session:SubmitLine(e"OPEN \"CONS:\" FOR OUTPUT AS 3:PRINT #3,\"RAW\";:RESET",cancel))
        Assert.Contains("SCREEN",output:ToString())
        Assert.Contains("RAW",output:ToString())
        Assert.True(session:SubmitLine(e"OPEN \"NUL\" FOR INPUT AS 1:IF EOF(1)<>-1 OR LOF(1)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"OPEN \"NUL\" FOR OUTPUT AS 2:PRINT #2,\"DISCARD\":CLOSE",cancel))
        Assert.DoesNotContain("DISCARD",output:ToString())
    END METHOD
END CLASS
