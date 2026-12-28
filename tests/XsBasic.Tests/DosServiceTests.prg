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
    PUBLIC METHOD Cp437DiskNamesPreserveExtendedBytesAndHostAliases() AS VOID
        // DOS 3.3 supports OEM filename bytes. The hosted CP437 case table
        // preserves unpaired extended bytes, including FFh (Unicode NBSP).
        VAR root := Directory.CreateTempSubdirectory("xsbasic-dos-cp437-"):FullName
        VAR accented := BasicText.Decode(<BYTE>{0x90})+".DAT"
        VAR renamed := BasicText.Decode(<BYTE>{0x99})+".DAT"
        VAR leading := BasicText.Decode(<BYTE>{0xff})+"X.DAT"
        VAR trailing := "X"+BasicText.Decode(<BYTE>{0xff})
        VAR graphicsName := BasicText.Decode(<BYTE>{0xb0})+".DAT"
        VAR directoryName := BasicText.Decode(<BYTE>{0xb1})
        VAR longName := "native long file.dat"
        TRY
            USING VAR output := StringWriter{}
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+root,"--drive","A"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            VAR cancel := CancellationToken.None
            Submit(session,e"OPEN CHR$(130)+\".DAT\" FOR OUTPUT AS #1:PRINT #1,\"E\";")
            Submit(session,"IF PEEK(VARPTR(#1)+2)<>144 OR PEEK(VARPTR(#1)+3)<>32 OR PEEK(VARPTR(#1)+10)<>68 THEN ERROR 5")
            Submit(session,"CLOSE")
            Assert.True(File.Exists(Path.Combine(root,accented)))
            Submit(session,e"OPEN CHR$(144)+\".DAT\" FOR INPUT AS #1:IF INPUT$(1,#1)<>\"E\" THEN ERROR 5 ELSE CLOSE")
            Submit(session,e"OPEN CHR$(255)+\"X.DAT\" FOR OUTPUT AS #1:CLOSE")
            Submit(session,e"OPEN \"X\"+CHR$(255) FOR OUTPUT AS #1:CLOSE")
            Assert.True(File.Exists(Path.Combine(root,leading)))
            Assert.True(File.Exists(Path.Combine(root,trailing)))
            Assert.False(File.Exists(Path.Combine(root,"X.DAT")))
            Assert.False(File.Exists(Path.Combine(root,"X")))

            File.WriteAllBytes(Path.Combine(root,graphicsName),<BYTE>{71,26})
            VAR fileSystem := BasicDosFileSystem{options,BasicDosErrors{}}
            Assert.Equal(<STRING>{accented,graphicsName,leading},fileSystem:Files("*.DAT",cancel):Entries:Select({entry => entry:Name}):ToArray())
            output:GetStringBuilder():Clear()
            Submit(session,e"FILES CHR$(130)+\".?AT\"")
            Assert.Contains(BasicText.Decode(<BYTE>{0x90})+"       .DAT",output:ToString())
            Submit(session,e"NAME CHR$(130)+\".DAT\" AS CHR$(148)+\".DAT\"")
            Assert.False(File.Exists(Path.Combine(root,accented)))
            Assert.True(File.Exists(Path.Combine(root,renamed)))
            Submit(session,e"KILL CHR$(148)+\".???\"")
            Assert.False(File.Exists(Path.Combine(root,renamed)))

            Submit(session,"MKDIR CHR$(177):CHDIR CHR$(177)")
            Submit(session,e"OPEN CHR$(131)+\".TXT\" FOR OUTPUT AS #1:CLOSE")
            Assert.True(File.Exists(Path.Combine(root,directoryName,BasicText.Decode(<BYTE>{0x83})+".TXT")))
            output:GetStringBuilder():Clear()
            Submit(session,"FILES")
            Assert.Contains("A:\"+directoryName,output:ToString())
            Submit(session,e"CHDIR \"..\"")

            VAR nativePath := Path.Combine(root,longName)
            File.WriteAllBytes(nativePath,<BYTE>{78,26})
            Submit(session,e"OPEN \"native long file.dat\" FOR INPUT AS #1:IF INPUT$(1,#1)<>\"N\" THEN ERROR 5 ELSE CLOSE")
            VAR nativeAlias := BasicWindowsFileNames.ShortName(nativePath)
            IF nativeAlias != NULL
                Submit(session,e"OPEN \""+nativeAlias+e"\" FOR INPUT AS #1:IF INPUT$(1,#1)<>\"N\" THEN ERROR 5 ELSE CLOSE")
            ENDIF
            Assert.False(session:SubmitLine(e"OPEN CHR$(127)+\".DAT\" FOR OUTPUT AS #1",cancel))
            Submit(session,"IF ERR<>64 THEN ERROR 5")
            Submit(session,"10 A%=73")
            Submit(session,e"SAVE CHR$(176)+\"PG\",A")
            Assert.True(File.Exists(Path.Combine(root,BasicText.Decode(<BYTE>{0xb0})+"PG.BAS")))
            Submit(session,"NEW")
            Submit(session,e"LOAD CHR$(176)+\"PG\",R")
            Submit(session,"IF A%<>73 THEN ERROR 5")
        FINALLY
            Directory.Delete(root,TRUE)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DosWildcardsMatchSpacePaddedFieldsAndExpandStars() AS VOID
        // MS-DOS 3.3 function 29h expands the rest of each starred field;
        // question marks can also match its trailing space padding.
        VAR root := Directory.CreateTempSubdirectory("xsbasic-dos-wildcard-"):FullName
        TRY
            FOREACH filename AS STRING IN <STRING>{"A","A.DAT","A.X","AB.DAT","ABC.DAT","AZ.DAT","OTHER.DAT"}
                File.WriteAllBytes(Path.Combine(root,filename),<BYTE>{65,26})
            NEXT
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+root,"--drive","A"}}:SessionOptions
            VAR fileSystem := BasicDosFileSystem{options,BasicDosErrors{}}
            VAR cancel := CancellationToken.None
            Assert.Equal(<STRING>{"A.DAT","AB.DAT","AZ.DAT"},fileSystem:Files("A?.DAT",cancel):Entries:Select({entry => entry:Name}):ToArray())
            Assert.Equal(<STRING>{"A.DAT","AB.DAT","ABC.DAT","AZ.DAT"},fileSystem:Files("A*Z.DAT",cancel):Entries:Select({entry => entry:Name}):ToArray())
            Assert.Equal(<STRING>{"A","A.DAT","A.X"},fileSystem:Files("A.???",cancel):Entries:Select({entry => entry:Name}):ToArray())
            Assert.Equal(<STRING>{"A","A.DAT","A.X"},fileSystem:Files("A.*X",cancel):Entries:Select({entry => entry:Name}):ToArray())
            Assert.Equal(<STRING>{"A"},fileSystem:Files("*",cancel):Entries:Select({entry => entry:Name}):ToArray())
            Assert.Equal(7,fileSystem:Files("*.*",cancel):Entries:Count)

            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            Submit(session,e"KILL \"A?.DAT\"")
            Assert.False(File.Exists(Path.Combine(root,"A.DAT")))
            Assert.False(File.Exists(Path.Combine(root,"AB.DAT")))
            Assert.False(File.Exists(Path.Combine(root,"AZ.DAT")))
            Assert.True(File.Exists(Path.Combine(root,"ABC.DAT")))
            Submit(session,e"KILL \"A*Z.DAT\"")
            Assert.False(File.Exists(Path.Combine(root,"ABC.DAT")))
            Assert.True(File.Exists(Path.Combine(root,"OTHER.DAT")))
            Assert.True(File.Exists(Path.Combine(root,"A.X")))
            Assert.True(File.Exists(Path.Combine(root,"A")))
        FINALLY
            Directory.Delete(root,TRUE)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DosMutationPrecedesTrailingSyntaxAndChecksTheOldNameFirst() AS VOID
        // GIODSK KILL and NAME return after the DOS operation. NAME checks
        // source existence and CHKFOP before consuming AS and the new name.
        VAR root := Directory.CreateTempSubdirectory("xsbasic-dos-order-"):FullName
        TRY
            FOREACH filename AS STRING IN <STRING>{"DROP.DAT","OLD.DAT","OPEN.DAT","TARGET.DAT","DIRECT.DAT"}
                File.WriteAllBytes(Path.Combine(root,filename),<BYTE>{65,26})
            NEXT
            USING VAR output := StringWriter{}
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+root,"--drive","A"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            FOREACH source AS STRING IN <STRING>{;
                "10 ON ERROR GOTO 900",;
                e"20 KILL \"DROP.DAT\" 123",;
                e"30 KILL \"MISSING.DAT\" 123",;
                e"40 NAME \"MISSING.DAT\"",;
                e"50 NAME \"OLD.DAT\" AS \"NEW.DAT\" 123",;
                e"60 OPEN \"OPEN.DAT\" FOR INPUT AS 1",;
                e"70 NAME \"OPEN.DAT\"",;
                e"80 KILL \"OPEN.DAT\" 123",;
                "90 CLOSE",;
                e"100 NAME \"\" AS \"IGNORED.DAT\"",;
                e"110 NAME \"NEW.DAT\" AS \"\"",;
                e"120 NAME \"NEW.DAT\" AS \"TARGET.DAT\" 123",;
                e"130 NAME \"MISSING.DAT\" AS 123",;
                "140 END",;
                "900 WRITE ERR,ERL:RESUME NEXT"}
                Submit(session,source)
            NEXT
            Submit(session,"RUN")
            VAR expected := <STRING>{"2,20","53,30","53,40","2,50","55,70","55,80","64,100","64,110","58,120","53,130"}
            Assert.Equal(String.Join(Environment.NewLine,expected)+Environment.NewLine,output:ToString())
            Assert.False(File.Exists(Path.Combine(root,"DROP.DAT")))
            Assert.False(File.Exists(Path.Combine(root,"OLD.DAT")))
            Assert.False(File.Exists(Path.Combine(root,"IGNORED.DAT")))
            FOREACH filename AS STRING IN <STRING>{"NEW.DAT","OPEN.DAT","TARGET.DAT"}
                Assert.Equal(<BYTE>{65,26},File.ReadAllBytes(Path.Combine(root,filename)))
            NEXT

            Submit(session,"ON ERROR GOTO 0")
            output:GetStringBuilder():Clear()
            Assert.False(session:SubmitLine(e"KILL \"DIRECT.DAT\" 123",CancellationToken.None))
            Assert.Contains("Syntax error",output:ToString())
            Assert.False(File.Exists(Path.Combine(root,"DIRECT.DAT")))
        FINALLY
            Directory.Delete(root,TRUE)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD WildcardKillChecksEveryOpenMatchBeforeDeleting() AS VOID
        // The DOS conflict check precedes deletion. An earlier directory
        // match must survive an open later match, including another session.
        VAR root := Directory.CreateTempSubdirectory("xsbasic-dos-open-match-"):FullName
        VAR first := Path.Combine(root,"A1.TMP")
        VAR last := Path.Combine(root,"Z1.TMP")
        TRY
            File.WriteAllBytes(first,<BYTE>{65,26})
            File.WriteAllBytes(last,<BYTE>{90,26})
            VAR options := BasicHostOptions{<STRING>{"--mount","A="+root,"--drive","A"}}:SessionOptions
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            USING VAR other := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
            Submit(other,e"OPEN \"Z1.TMP\" FOR INPUT AS #1")
            Assert.False(session:SubmitLine(e"KILL \"*.TMP\"",CancellationToken.None))
            Submit(session,"IF ERR<>55 THEN ERROR 5")
            Assert.Equal(<BYTE>{65,26},File.ReadAllBytes(first))
            Assert.True(File.Exists(last))
            Submit(other,e"IF INPUT$(1,#1)<>\"Z\" THEN ERROR 5 ELSE CLOSE")
            Submit(session,e"KILL \"*.TMP\"")
            Assert.False(File.Exists(first))
            Assert.False(File.Exists(last))
        FINALLY
            Directory.Delete(root,TRUE)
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
