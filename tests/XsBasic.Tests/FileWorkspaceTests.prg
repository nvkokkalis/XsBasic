USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS FileWorkspaceTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD PublishedDeviceNumbersModesAndColumnsAreVisibleThroughVarptr() AS VOID
        // Microsoft User's Guide Table 7, offsets relative to the mode byte.
        VAR options := BasicHostOptions{<STRING>{"/F:8","--com1","loopback","--com2","loopback"}}:SessionOptions
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"OPEN \"KYBD:\" AS #1:OPEN \"SCRN:\" FOR OUTPUT AS #2:OPEN \"LPT1:\" FOR OUTPUT AS #3")
        Submit(session,e"OPEN \"LPT2:\" FOR OUTPUT AS #4:OPEN \"LPT3:\" FOR OUTPUT AS #5")
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS #6:OPEN \"COM2:9600,N,8,1,ASC\" AS #7:OPEN \"NUL\" FOR APPEND AS #8")
        Submit(session,"IF PEEK(VARPTR(#1))<>1 OR PEEK(VARPTR(#1)+46)<>255 OR PEEK(VARPTR(#2)+46)<>254 THEN ERROR 5")
        Submit(session,"IF PEEK(VARPTR(#3)+46)<>253 OR PEEK(VARPTR(#4)+46)<>249 OR PEEK(VARPTR(#5)+46)<>248 THEN ERROR 5")
        Submit(session,"IF PEEK(VARPTR(#6)+46)<>251 OR PEEK(VARPTR(#7)+46)<>250 OR PEEK(VARPTR(#8))<>16 THEN ERROR 5")
        Submit(session,"IF PEEK(VARPTR(#6)+43)<>1 OR PEEK(VARPTR(#7)+43)<>0 OR PEEK(VARPTR(#2)+47)<>80 THEN ERROR 5")
        Submit(session,e"PRINT #2,\"XY\";:PRINT #8,\"ABC\";:WIDTH #8,40")
        Submit(session,"IF PEEK(VARPTR(#2)+48)<>2 OR PEEK(VARPTR(#2)+50)<>2 THEN ERROR 5")
        Submit(session,"IF PEEK(VARPTR(#8)+47)<>40 OR PEEK(VARPTR(#8)+48)<>3 OR PEEK(VARPTR(#8)+50)<>3 THEN ERROR 5")
        Submit(session,"CLOSE:IF PEEK(VARPTR(#8))<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD SequentialHeaderTracksDriveFcbSectorAndBackedUpByte() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-header-"):FullName
        VAR filename := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR options := BasicHostOptions{<STRING>{"--mount","B="+folder,"--drive","B"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS #1:P%=VARPTR(#1):PRINT #1,\"ABC\";")
            Submit(session,"IF PEEK(P%)<>2 OR PEEK(P%+1)<>2 OR PEEK(P%+46)<>1 OR PEEK(P%+2)<>68 THEN ERROR 5")
            Submit(session,"IF PEEK(P%+41)<>3 OR PEEK(P%+51)<>65 OR PEEK(P%+53)<>67 OR PEEK(P%+48)<>3 THEN ERROR 5")
            Submit(session,e"CLOSE #1:OPEN \"DATA.DAT\" FOR INPUT AS #1")
            Submit(session,"IF PEEK(P%)<>1 OR PEEK(P%+39)<>1 OR PEEK(P%+41)<>4 OR PEEK(P%+42)<>4 THEN ERROR 5")
            Submit(session,"IF EOF(1)<>0 OR PEEK(P%+44)<>65 OR (PEEK(P%+49) AND 128)=0 OR PEEK(P%+42)<>3 THEN ERROR 5")
            Submit(session,e"IF INPUT$(1,#1)<>\"A\" OR (PEEK(P%+49) AND 128)<>0 OR PEEK(P%+42)<>3 THEN ERROR 5")
            Submit(session,"CLOSE")
            Assert.Equal(<BYTE>{65,66,67,26},File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD LogicalAndPhysicalRandomRecordsUseTheDocumentedGuestBuffer() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-record-header-"):FullName
        VAR filename := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A","/S:256"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            Submit(session,e"OPEN \"DATA.DAT\" AS #1 LEN=200:FIELD #1,200 AS R$:P%=VARPTR(#1)")
            Submit(session,e"LSET R$=STRING$(200,65):PUT #1,2")
            Submit(session,"IF PEEK(P%)<>4 OR PEEK(P%+179)<>200 OR LOC(1)<>2 OR PEEK(P%+39)<>3 THEN ERROR 5")
            Submit(session,"IF PEEK(P%+181)<>4 OR PEEK(P%+183)<>2 OR PEEK(P%+51)<>65 OR PEEK(P%+66)<>65 OR PEEK(P%+67)<>0 THEN ERROR 5")
            Submit(session,"GET #1,1:IF LOC(1)<>1 OR PEEK(P%+39)<>2 OR PEEK(P%+181)<>2 OR PEEK(P%+183)<>1 THEN ERROR 5")
            Submit(session,"IF R$<>STRING$(200,0) OR PEEK(P%+51)<>0 OR PEEK(P%+122)<>0 OR PEEK(P%+123)<>65 THEN ERROR 5")
            Submit(session,"GET #1,2:POKE P%+188,90:IF ASC(R$)<>90 OR PEEK(P%+186)<>0 THEN ERROR 5")
            Submit(session,"CLOSE")
            // A neighbouring locked record prevents a full-sector snapshot,
            // while the requested logical record remains accessible.
            Submit(session,e"OPEN \"DATA.DAT\" SHARED AS #1 LEN=16:OPEN \"DATA.DAT\" SHARED AS #2 LEN=16:LOCK #2,1")
            Submit(session,"FIELD #1,16 AS R$:GET #1,2:IF R$<>STRING$(16,0) THEN ERROR 5")
            Submit(session,"UNLOCK #2,1:CLOSE")
            VAR actual := File.ReadAllBytes(filename)
            Assert.Equal(400,actual:Length)
            Assert.All<BYTE>(actual[0 .. 200],{ character => Assert.Equal((BYTE)0,character) })
            Assert.All<BYTE>(actual[200 .. 400],{ character => Assert.Equal((BYTE)65,character) })
        FINALLY
            File.Delete(filename)
            Directory.Delete(folder)
        END TRY
    END METHOD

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
