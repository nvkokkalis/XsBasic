USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS DosFailingPrinter INHERIT MemoryStream
    PUBLIC OVERRIDE METHOD WriteByte(value AS BYTE) AS VOID
        THROW IOException{"Out of paper",28}
    END METHOD
END CLASS

PUBLIC CLASS DosServiceTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD DrivesDirectoriesWildcardsAndNamesUseSessionPaths() AS VOID
        VAR originalDirectory := Directory.GetCurrentDirectory()
        VAR root := Directory.CreateTempSubdirectory("xsbasic-dos-"):FullName
        VAR other := Path.Combine(root,"B")
        VAR sub := Path.Combine(root,"SUB")
        VAR second := Path.Combine(other,"OTHER")
        Directory.CreateDirectory(other)
        VAR firstFile := Path.Combine(sub,"FIRST.DAT")
        VAR renamed := Path.Combine(sub,"RENAMED.DAT")
        VAR extensionless := Path.Combine(sub,"FILE")
        VAR secondFile := Path.Combine(second,"SECOND.DAT")
        TRY
            USING VAR output := StringWriter{}
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+root,"--mount","B="+other,"--drive","A"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            Submit(session,e"MKDIR \"SUB\":CHDIR \"SUB\":MKDIR \"B:OTHER\":CHDIR \"B:OTHER\"")
            Assert.Equal(originalDirectory,Directory.GetCurrentDirectory())
            Submit(session,e"OPEN \"FIRST.DAT\" FOR OUTPUT AS 1:PRINT #1,\"A\";:CLOSE")
            Submit(session,e"OPEN \"B:SECOND.DAT\" FOR OUTPUT AS 1:PRINT #1,\"B\";:CLOSE")
            Assert.True(File.Exists(firstFile))
            Assert.True(File.Exists(secondFile))
            Assert.False(session:SubmitLine(e"NAME \"FIRST.DAT\" AS \"B:MOVE.DAT\"",CancellationToken.None))
            Submit(session,"IF ERR<>74 OR EXTERR(0)<>17 THEN ERROR 5")
            Submit(session,e"NAME \"FIRST.DAT\" AS \"RENAMED.DAT\"")
            Assert.False(File.Exists(firstFile))
            Assert.True(File.Exists(renamed))
            Submit(session,e"OPEN \"FILE.\" FOR OUTPUT AS 1:CLOSE")
            Assert.True(File.Exists(extensionless))
            Assert.False(session:SubmitLine(e"NAME \"RENAMED.DAT\" AS \"FILE.\"",CancellationToken.None))
            Submit(session,"IF ERR<>58 THEN ERROR 5")
            Assert.False(session:SubmitLine(e"MKDIR \"MISSING\\NEW\"",CancellationToken.None))
            Submit(session,"IF ERR<>76 THEN ERROR 5")
            Assert.False(session:SubmitLine(e"MKDIR \"A:\\SUB\"",CancellationToken.None))
            Submit(session,"IF ERR<>75 THEN ERROR 5")
            Assert.False(session:SubmitLine(e"FILES \"NO*.DAT\"",CancellationToken.None))
            Submit(session,"IF ERR<>53 THEN ERROR 5")
            Submit(session,e"CHDIR \"A:\\\"")
            Assert.False(session:SubmitLine(e"RMDIR \"SUB\"",CancellationToken.None))
            Submit(session,"IF ERR<>75 THEN ERROR 5")
            Submit(session,e"CHDIR \"SUB\"")
            output:GetStringBuilder():Clear()
            Submit(session,e"FILES \"R*.DAT\"")
            Assert.Contains("A:\SUB",output:ToString())
            Assert.Contains("RENAMED",output:ToString())
            Assert.DoesNotContain("SECOND",output:ToString())
            Assert.Contains("Bytes free",output:ToString())
            output:GetStringBuilder():Clear()
            Submit(session,e"FILES \"B:\"")
            Assert.Contains("B:\OTHER",output:ToString())
            Assert.Contains("SECOND",output:ToString())
            Submit(session,e"OPEN \"RENAMED.DAT\" FOR INPUT AS 1")
            Assert.False(session:SubmitLine(e"KILL \"R*.DAT\"",CancellationToken.None))
            Submit(session,"IF ERR<>55 THEN ERROR 5")
            Submit(session,e"CLOSE 1:KILL \"R*.DAT\":KILL \"F?LE\"")
            Assert.False(File.Exists(renamed))
            Assert.False(File.Exists(extensionless))
            Assert.False(session:SubmitLine(e"RMDIR \"A:\\SUB\"",CancellationToken.None))
            Submit(session,"IF ERR<>75 THEN ERROR 5")
            Submit(session,e"CHDIR \"A:\\\":RMDIR \"SUB\"")
            Assert.False(Directory.Exists(sub))
            Submit(session,e"KILL \"B:*.DAT\":CHDIR \"B:\\\":RMDIR \"B:OTHER\"")
            Assert.False(Directory.Exists(second))
            Assert.Equal(originalDirectory,Directory.GetCurrentDirectory())
        FINALLY
            FOREACH filename AS STRING IN <STRING>{firstFile,renamed,extensionless,secondFile}
                IF File.Exists(filename)
                    File.Delete(filename)
                ENDIF
            NEXT
            IF Directory.Exists(sub)
                Directory.Delete(sub)
            ENDIF
            IF Directory.Exists(second)
                Directory.Delete(second)
            ENDIF
            Directory.Delete(other)
            Directory.Delete(root)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD EnvironmentIsOrderedCaseSensitiveAndSessionOwned() AS VOID
        VAR name := "XsBasicTest"+Guid.NewGuid():ToString("N")
        VAR second := name+"B"
        USING VAR session := BasicSession{TextWriter.Null}
        USING VAR another := BasicSession{TextWriter.Null}
        Submit(session,e"ENVIRON \""+name+e"=first value\"")
        Submit(session,e"ENVIRON \""+second+e" second\"")
        Submit(session,e"ENVIRON \""+name+e"=third\"")
        Submit(session,e"IF ENVIRON$(\""+name+e"\")<>\"third\" THEN ERROR 5")
        Submit(session,e"IF ENVIRON$(\""+name:ToUpperInvariant()+e"\")<>\"\" THEN ERROR 5")
        Submit(another,e"IF ENVIRON$(\""+name+e"\")<>\"\" THEN ERROR 5")
        // The DOS guide removes an existing entry and appends its replacement.
        Submit(session,"10 FOR I%=1 TO 255")
        Submit(session,e"20 IF ENVIRON$(I%)=\""+name+e"=third\" THEN P%=I%")
        Submit(session,e"30 IF ENVIRON$(I%)=\""+second+e"=second\" THEN Q%=I%")
        Submit(session,"40 NEXT I%")
        Submit(session,"50 IF Q%=0 OR P%<=Q% THEN ERROR 5")
        Submit(session,"RUN")
        Submit(session,e"ENVIRON \""+name+e"=;\"")
        Submit(session,e"IF ENVIRON$(\""+name+e"\")<>\"\" THEN ERROR 5")
        Assert.Null(Environment.GetEnvironmentVariable(name))
        Assert.Null(Environment.GetEnvironmentVariable(second))
        Assert.False(session:SubmitLine("PRINT ENVIRON$(0)",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ExtendedErrorsDescribeDosFailuresAndSurviveOrdinaryBasicErrors() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-errors-"):FullName
        VAR dataPath := Path.Combine(folder,"EXISTS.DAT")
        TRY
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            Submit(session,e"IF EXTERR(0)<>0 OR ERDEV<>0 OR ERDEV$<>\"\" THEN ERROR 5")
            Assert.False(session:SubmitLine(e"OPEN \"MISSING.DAT\" FOR INPUT AS 1",CancellationToken.None))
            Submit(session,"IF ERR<>53 OR EXTERR(0)<>2 OR EXTERR(1)<>8 OR EXTERR(2)<>4 OR EXTERR(3)<>2 THEN ERROR 5")
            Assert.False(session:SubmitLine("ERROR 5",CancellationToken.None))
            Submit(session,"IF ERR<>5 OR EXTERR(0)<>2 OR ERDEV<>0 THEN ERROR 5")
            Assert.False(session:SubmitLine(e"CHDIR \"MISSING\"",CancellationToken.None))
            Submit(session,"IF ERR<>76 OR EXTERR(0)<>3 THEN ERROR 5")
            Submit(session,e"OPEN \"EXISTS.DAT\" FOR OUTPUT AS 1:IF EXTERR(0)<>0 THEN ERROR 5")
            Submit(session,"CLOSE")
            Assert.False(session:SubmitLine("PRINT EXTERR(4)",CancellationToken.None))
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CriticalPrinterFailureProvidesDeviceCodeAndName() AS VOID
        USING VAR spool := DosFailingPrinter{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{spool}}
        Assert.False(session:SubmitLine(e"LPRINT \"TEST\"",CancellationToken.None))
        Submit(session,e"IF ERR<>27 OR ERDEV<>&H8009 OR ERDEV$<>\"LPT1:   \" THEN ERROR 5")
        Submit(session,"IF EXTERR(0)<>28 OR EXTERR(1)<>1 OR EXTERR(2)<>7 OR EXTERR(3)<>4 THEN ERROR 5")
    END METHOD
END CLASS
