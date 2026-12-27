USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ChainAndFileLifecycleTests
    PRIVATE STATIC METHOD SessionIn(folder AS STRING, output AS TextWriter) AS BasicSession
        VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A"}}:SessionOptions
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD ProgramTransitionsAndContinuationRetainOrCloseFiles() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-chain-"):FullName
        VAR programPath := Path.Combine(folder,"KEEP.BAS")
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR program := BasicProgram{}
            program:TryEdit(e"10 PRINT #1,\"KEEP\";")
            program:TryEdit("20 STOP")
            program:TryEdit(e"30 PRINT #1,\"RESUME\";")
            program:TryEdit("40 END")
            BasicProgramCodec.SaveAscii(program,programPath)
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS #1")
            Submit(session,e"RUN \"KEEP\",R")
            Submit(session,"IF PEEK(VARPTR(#1))<>2 THEN ERROR 5")
            Submit(session,"CONT")
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")
            Assert.Equal(BasicText.Encode("KEEPRESUME"+((CHAR)26):ToString()),File.ReadAllBytes(dataPath))

            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS #1:PRINT #1,\"X\";")
            Submit(session,e"LOAD \"KEEP\"")
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")
            Assert.Equal(BasicText.Encode("X"+((CHAR)26):ToString()),File.ReadAllBytes(dataPath))

            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1")
            Submit(session,"RENUM 100")
            Submit(session,"IF PEEK(VARPTR(#1))<>2 THEN ERROR 5")
            Assert.False(session:SubmitLine("ERROR 5",CancellationToken.None))
            Submit(session,"IF PEEK(VARPTR(#1))<>2 THEN ERROR 5")
            Assert.False(session:SubmitLine("CLEAR ,,100",CancellationToken.None))
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")

            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1")
            Submit(session,"500 END")
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1:NEW")
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")
        FINALLY
            File.Delete(programPath)
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DisposedSessionFlushesAndReleasesFilesAndCannotReopenThem() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-close-"):FullName
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1:PRINT #1,\"DONE\";")
            session:Dispose()
            Assert.Equal(<BYTE>{68,79,78,69,26},File.ReadAllBytes(dataPath))
            Assert.Throws<ObjectDisposedException>({ => session:SubmitLine(e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1",CancellationToken.None) })
            Assert.Throws<ObjectDisposedException>({ => session:RunFile("MISSING.BAS",CancellationToken.None) })
            USING VAR another := SessionIn(folder,TextWriter.Null)
            Submit(another,e"OPEN \"DATA.DAT\" FOR INPUT AS 1:IF INPUT$(4,1)<>\"DONE\" THEN ERROR 5")
            Submit(another,"CLOSE")
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CommonTransfersTypedValuesArraysAndFieldAliasesInAllFormats() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-common-"):FullName
        VAR targetPath := Path.Combine(folder,"NEXT.BAS")
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR target := BasicProgram{}
            target:TryEdit("10 IF A%<>7 OR B%(1)<>11 OR B%(2)<>12 OR Y<>0 OR A<>0 THEN ERROR 5")
            target:TryEdit(e"20 IF X$<>\"HELLO\" OR Z%<>21 OR R$<>\"AB      \" THEN ERROR 5")
            target:TryEdit("25 IF MKS$(C!)<>CHR$(1)+CHR$(2)+CHR$(3)+CHR$(129) THEN ERROR 5")
            target:TryEdit("30 DATA 77:READ D%:IF D%<>77 THEN ERROR 5")
            target:TryEdit(e"40 LSET R$=\"TARGET\":PUT #1,1:END")
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                BasicProgramCodec.Save(target,targetPath,format)
                USING VAR session := SessionIn(folder,TextWriter.Null)
                Submit(session,"10 OPTION BASE 1:DEFINT A-D:DIM B(2):A=7:B(1)=11:B(2)=12")
                Submit(session,e"20 X$=\"HELLO\":Y=9:Z%=21:OPEN \"DATA.DAT\" AS 1 LEN=8:FIELD 1,8 AS R$:LSET R$=\"AB\"")
                Submit(session,"30 DATA 5,6:READ D%")
                Submit(session,"35 C!=CVS(CHR$(1)+CHR$(2)+CHR$(3)+CHR$(129))")
                Submit(session,e"40 CHAIN \"NEXT\"")
                Submit(session,"50 COMMON A,B(2),X$,R$,C!,A,UNDEF%,M[1]")
                Submit(session,"60 IF 1 THEN COMMON Y")
                Submit(session,"70 IF 0 THEN PRINT 1:COMMON Z%")
                Submit(session,"RUN")
                Assert.Equal(BasicText.Encode("TARGET  "),File.ReadAllBytes(dataPath))
            NEXT
        FINALLY
            File.Delete(targetPath)
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD LoadKeepingFilesAndImplicitEndRetainTheFileUntilOrdinaryRun() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-loadr-"):FullName
        VAR programPath := Path.Combine(folder,"FALL.BAS")
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR program := BasicProgram{}
            program:TryEdit(e"10 PRINT #1,\"X\";")
            BasicProgramCodec.SaveAscii(program,programPath)
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1:LOAD \"FALL\",R")
            Submit(session,"IF PEEK(VARPTR(#1))<>2 THEN ERROR 5")
            Submit(session,e"PRINT #1,\"Y\";")
            Assert.False(session:SubmitLine("RUN",CancellationToken.None))
            Submit(session,"IF ERR<>52 OR PEEK(VARPTR(#1))<>0 THEN ERROR 5")
            Assert.Equal(BasicText.Encode("XY"+((CHAR)26):ToString()),File.ReadAllBytes(dataPath))
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1:MERGE \"FALL\"")
            Submit(session,"IF PEEK(VARPTR(#1))<>0 THEN ERROR 5")
            Submit(session,e"OPEN \"DATA.DAT\" FOR OUTPUT AS 1:PRINT #1,\"EXIT\";:SYSTEM")
            Assert.Equal(BasicText.Encode("EXIT"+((CHAR)26):ToString()),File.ReadAllBytes(dataPath))
        FINALLY
            File.Delete(programPath)
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InsufficientMemoryWhileStagingChainLeavesExistingFilesAndVariables() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-chainmem-"):FullName
        VAR programPath := Path.Combine(folder,"BIG.BAS")
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("100 REM "+String{'X',220})
            BasicProgramCodec.SaveAscii(program,programPath)
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,"10 COMMON A%")
            Submit(session,"CLEAR ,5400,512")
            Submit(session,e"A%=7:OPEN \"DATA.DAT\" AS 1 LEN=4")
            Assert.False(session:SubmitLine(e"CHAIN \"BIG\",,ALL",CancellationToken.None))
            Submit(session,"IF ERR<>7 OR A%<>7 OR PEEK(VARPTR(#1))<>4 THEN ERROR 5")
            Submit(session,"CLOSE")
        FINALLY
            File.Delete(programPath)
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ChainMergeAllRelocatesFunctionsAndRenumbersLocalDeleteRanges() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-overlay-"):FullName
        VAR overlayPath := Path.Combine(folder,"OVER.BAS")
        TRY
            VAR overlay := BasicProgram{}
            overlay:TryEdit("100 IF A<>9 OR B%(1)<>5 OR FN F%(3)<>5 THEN ERROR 5")
            overlay:TryEdit("110 END")
            BasicProgramCodec.SaveAscii(overlay,overlayPath)
            USING VAR output := StringWriter{}
            USING VAR session := SessionIn(folder,output)
            Submit(session,"10 DEFINT A:OPTION BASE 1")
            Submit(session,"20 DEF FN F%(X%)=X%+2")
            Submit(session,"30 A=9:DIM B%(2):B%(1)=5")
            Submit(session,e"40 CHAIN MERGE \"OVER\",100,ALL,DELETE 60-80")
            Submit(session,"60 PRINT 60")
            Submit(session,"80 PRINT 80")
            Submit(session,"RENUM 1000")
            Submit(session,"LIST")
            Assert.Contains(e"1030 CHAIN MERGE \"OVER\",100,ALL,DELETE 1040-1050",output:ToString())
            Submit(session,"RUN")
            output:GetStringBuilder():Clear()
            Submit(session,"LIST")
            Assert.Contains("100 IF A<>9",output:ToString())
            Assert.DoesNotContain("1040 PRINT",output:ToString())
            Assert.DoesNotContain("1050 PRINT",output:ToString())
        FINALLY
            File.Delete(overlayPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidMergeKeepsStateAndMissingChainStartInstallsTheProgram() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-chainerr-"):FullName
        VAR targetPath := Path.Combine(folder,"NEXT.BAS")
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            VAR target := BasicProgram{}
            target:TryEdit("100 END")
            BasicProgramCodec.Save(target,targetPath,BasicProgramFormat.Tokenized)
            USING VAR output := StringWriter{}
            USING VAR session := SessionIn(folder,output)
            Submit(session,"10 COMMON A%")
            Submit(session,e"A%=7:OPEN \"DATA.DAT\" AS 1 LEN=4")
            Assert.False(session:SubmitLine(e"CHAIN MERGE \"NEXT\",,ALL",CancellationToken.None))
            Submit(session,"IF ERR<>54 OR A%<>7 OR PEEK(VARPTR(#1))<>4 THEN ERROR 5")
            Assert.False(session:SubmitLine(e"CHAIN \"NEXT\",999,ALL",CancellationToken.None))
            Submit(session,"IF ERR<>5 OR A%<>7 OR PEEK(VARPTR(#1))<>4 THEN ERROR 5")
            output:GetStringBuilder():Clear()
            Submit(session,"LIST")
            Assert.Contains("100 END",output:ToString())
            Assert.DoesNotContain("10 COMMON",output:ToString())
            Assert.False(session:SubmitLine("CONT",CancellationToken.None))
            Submit(session,"CLOSE")
        FINALLY
            File.Delete(targetPath)
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD
END CLASS
