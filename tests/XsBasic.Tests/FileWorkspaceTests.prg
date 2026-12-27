USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS FileWorkspaceTests
    [Fact];
    PUBLIC METHOD HistoricalFileConfigurationAndPointers() AS VOID
        // MSDOSU's F_MODE is at block+6, and the 3.23 static area starts
        // at 0D65h with one internal block before the numbered files.
        VAR options := BasicHostOptions{<STRING>{"/F:&H2","/S:&O400","/I"}}:SessionOptions
        Assert.Equal(2,options:MaxFiles)
        Assert.Equal(256,options:MaxRecordLength)
        Assert.Equal(0x12AB,options:ProgramOrigin)
        Assert.Equal(0x126D,BasicSessionOptions{}:ProgramOrigin)
        Assert.Equal(0,BasicHostOptions{<STRING>{"--max-files","0"}}:SessionOptions:MaxFiles)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"/F:256"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--max-reclen","0"}} })
        Assert.Throws<ArgumentException>({ => BasicSessionOptions{255,32767} })

        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("IF FRE(0)<>60238 OR VARPTR(#1)<>&HF2D OR VARPTR(#2)<>&H10EF THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF PEEK(VARPTR(#1)-5)<>1 OR PEEK(VARPTR(#2))<>0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("PRINT VARPTR(#0)",cancel))
        Assert.False(session:SubmitLine("PRINT VARPTR(#3)",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD NonDefaultOriginSupportsDataFunctionsAndGuestWrites() AS VOID
        VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,BasicSessionOptions{2,256}}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("10 DATA 3,4",cancel))
        Assert.True(session:SubmitLine("20 DEF FN F%(X%)=X%+1",cancel))
        Assert.True(session:SubmitLine("30 READ A%,B%:IF FN F%(A%)<>B% THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("RUN",cancel))
        Assert.True(session:SubmitLine("RENUM 100",cancel))
        Assert.True(session:SubmitLine("RESTORE:READ C%:IF C%<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE VARPTR(C%),9:IF C%<>9 OR FN F%(A%)<>4 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE VARPTR(#1)+188,123:IF FN F%(9)<>10 OR PEEK(VARPTR(#1)+188)<>123 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryProgramLinksUseTheSessionOrigin() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
        TRY
            VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,BasicSessionOptions{2,256}}
            VAR cancel := CancellationToken.None
            Assert.True(session:SubmitLine("10 END",cancel))
            Assert.True(session:SubmitLine(e"SAVE \""+filename+e"\"",cancel))
            VAR bytes := File.ReadAllBytes(filename)
            Assert.Equal((BYTE)0xFF,bytes[0])
            Assert.Equal(0x12B2,(INT)bytes[1]+((INT)bytes[2]<<8))
            Assert.True(BasicSession{TextWriter.Null}:RunFile(filename,cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
END CLASS
