USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ReferenceFileFormTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD SessionIn(folder AS STRING, output AS TextWriter) AS BasicSession
        VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A"}}:SessionOptions
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
    END METHOD

    [Fact];
    PUBLIC METHOD LineInputStopsAtTheStringLimitWithoutDiscardingTheRemainingLine() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-boundary-"):FullName
        VAR dataPath := Path.Combine(folder,"LONG.DAT")
        TRY
            // DSKCOM STRCHR returns instead of fetching the next byte
            // when the 255-character buffer becomes full.
            File.WriteAllBytes(dataPath,BasicText.Encode(String{'A',255}+e"B\r\n"+String{'C',255}+e"\r\nTAIL\r\n"+((CHAR)26):ToString()))
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"I\",#1,\"LONG.DAT\":LINE INPUT #1,A$:IF A$<>STRING$(255,65) THEN ERROR 5")
            Submit(session,e"LINE INPUT #1,B$:IF B$<>\"B\" THEN ERROR 5")
            Submit(session,e"LINE INPUT #1,C$:IF C$<>STRING$(255,67) THEN ERROR 5")
            Submit(session,e"LINE INPUT #1,D$:IF D$<>\"\" THEN ERROR 5")
            Submit(session,e"LINE INPUT #1,E$:IF E$<>\"TAIL\" OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,"CLOSE #1")
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD FileInputResolvesDestinationsBeforeReadingAndRetainsCompletedLine() AS VOID
        // GWMAIN LOPDAT and DSKCOM DLINE evaluate PTRGET before FILIND
        // or INPDOR. A destination exists even if the subsequent read fails.
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-input-target-"):FullName
        VAR numericPath := Path.Combine(folder,"NUM.DAT")
        VAR linePath := Path.Combine(folder,"LINE.DAT")
        VAR eofPath := Path.Combine(folder,"EOF.DAT")
        TRY
            File.WriteAllBytes(numericPath,BasicText.Encode(e"11,22\r\n"+((CHAR)26):ToString()))
            File.WriteAllBytes(linePath,BasicText.Encode(e"FIRST\r\nSECOND\r\n"+((CHAR)26):ToString()))
            File.WriteAllBytes(eofPath,<BYTE>{26})
            USING VAR session := SessionIn(folder,TextWriter.Null)
            VAR cancel := CancellationToken.None
            Submit(session,e"OPEN \"I\",1,\"NUM.DAT\":DIM A%(0),S$(0):P=LOC(1)")
            Assert.False(session:SubmitLine("INPUT #1,A%(1)",cancel))
            Submit(session,"IF ERR<>9 OR LOC(1)<>P THEN ERROR 5")
            Assert.False(session:SubmitLine("INPUT #1,M%(0,0,0,0,0)",cancel))
            Submit(session,"IF ERR<>7 OR LOC(1)<>P THEN ERROR 5")
            Submit(session,"INPUT #1,B%,C%:IF B%<>11 OR C%<>22 OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,e"CLOSE #1:OPEN \"I\",1,\"LINE.DAT\":P=LOC(1)")
            Assert.False(session:SubmitLine("LINE INPUT #1,S$(1)",cancel))
            Submit(session,"IF ERR<>9 OR LOC(1)<>P THEN ERROR 5")
            Assert.False(session:SubmitLine("LINE INPUT #1,N%",cancel))
            Submit(session,"IF ERR<>13 OR VARPTR(N%)=0 OR LOC(1)<>P THEN ERROR 5")
            Assert.False(session:SubmitLine("LINE INPUT #1,X$ 123",cancel))
            Submit(session,e"LINE INPUT #1,Y$:IF X$<>\"FIRST\" OR Y$<>\"SECOND\" OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,e"CLOSE #1:OPEN \"I\",1,\"EOF.DAT\"")
            Assert.False(session:SubmitLine("INPUT #1,Z%",cancel))
            Submit(session,"IF ERR<>62 OR VARPTR(Z%)=0 OR Z%<>0 THEN ERROR 5")
            Assert.False(session:SubmitLine("LINE INPUT #1,Z$",cancel))
            Submit(session,e"IF ERR<>62 OR VARPTR(Z$)=0 OR Z$<>\"\" THEN ERROR 5")
            Submit(session,"CLOSE")
        FINALLY
            File.Delete(numericPath)
            File.Delete(linePath)
            File.Delete(eofPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD NumberedFileInputTreatsSignedRadixPrefixesAsZero() AS VOID
        // DSKCOM NUMIMK enters FIN or FINDBL, whose radix path precedes signs.
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-number-prefix-"):FullName
        VAR dataPath := Path.Combine(folder,"NUM.DAT")
        TRY
            File.WriteAllBytes(dataPath,BasicText.Encode(e"-&H10,+&O10,&H10,-16,12X\r\n"+((CHAR)26):ToString()))
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"I\",1,\"NUM.DAT\":INPUT #1,A%,B#,C%,D%,E%")
            Submit(session,"IF A%<>0 OR B#<>0 OR C%<>16 OR D%<>-16 OR E%<>12 OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,"CLOSE")
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD WriteEmitsSeparatorsBeforeTheFollowingOperand() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-write-"):FullName
        VAR dataPath := Path.Combine(folder,"PART.DAT")
        TRY
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"O\",1,\"PART.DAT\"")
            Assert.False(session:SubmitLine("WRITE #1,1,",CancellationToken.None))
            Assert.False(session:SubmitLine(e"WRITE #1,2;\"A\",1+",CancellationToken.None))
            Submit(session,"CLOSE 0,255,#1")
            // FIVEO WASEMI writes the comma before the next FRMEVL.
            Assert.Equal(BasicText.Encode(e"1,2,\"A\","+((CHAR)26):ToString()),File.ReadAllBytes(dataPath))
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD RandomEofTracksBackedUpBytesLogicalEndAndSuccessfulPut() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-record-"):FullName
        VAR dataPath := Path.Combine(folder,"REC.DAT")
        TRY
            File.WriteAllBytes(dataPath,BasicText.Encode("12 X"))
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,e"OPEN \"R\",#1,\"REC.DAT\",8:FIELD #1:FIELD #1,8 AS R$:GET #1,1")
            Submit(session,"IF EOF(1)<>-1 THEN ERROR 5")
            Submit(session,"INPUT #1,A%:IF A%<>12 OR EOF(1)<>0 THEN ERROR 5")
            Submit(session,e"IF INPUT$(1,#1)<>\"X\" OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,e"LSET R$=\"A\"+CHR$(26)+\"BCDEF\":PUT #1,1:IF EOF(1)<>0 OR LOF(1)<>8 THEN ERROR 5")
            Submit(session,e"GET #1,1:IF INPUT$(1,#1)<>\"A\" THEN ERROR 5")
            Assert.False(session:SubmitLine("A$=INPUT$(1,#1)",CancellationToken.None))
            Submit(session,"IF ERR<>62 OR EOF(1)<>-1 THEN ERROR 5")
            Submit(session,e"LSET R$=\"ABCDEFGH\":PUT #1,1:IF EOF(1)<>0 THEN ERROR 5")
            Submit(session,"GET 1,1:IF LOC(1)<>1 OR EOF(1)<>0 THEN ERROR 5")
            Submit(session,e"IF INPUT$(8,1)<>\"ABCDEFGH\" THEN ERROR 5")
            Submit(session,"RESET")
            Assert.Equal(BasicText.Encode("ABCDEFGH"),File.ReadAllBytes(dataPath))
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD LowMemoryStartupDerivesStackFromAvailableWorkspace() AS VOID
        VAR options := BasicHostOptions{<STRING>{"/M:8001"}}:SessionOptions
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        // 8000 (even startup top), 4717 workspace origin, stack 410,
        // three-byte empty program, two-byte stack/string boundary.
        Submit(session,"IF FRE(0)<>2868 THEN ERROR 5")
        Submit(session,"CLEAR ,8001:IF FRE(0)<>2869 THEN ERROR 5")
        Submit(session,"CLEAR ,,512:IF FRE(0)<>2767 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD FileErrorFormsAndBareDirectoryListingPreserveOtherHandles() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-files-"):FullName
        VAR firstPath := Path.Combine(folder,"FIRST.DAT")
        VAR secondPath := Path.Combine(folder,"SECOND.DAT")
        TRY
            USING VAR output := StringWriter{}
            USING VAR session := SessionIn(folder,output)
            Submit(session,e"OPEN \"FIRST.DAT\" FOR OUTPUT AS #1:OPEN \"SECOND.DAT\" AS #2 LEN=4")
            Assert.False(session:SubmitLine("PRINT EOF(1)",CancellationToken.None))
            Submit(session,"IF ERR<>54 THEN ERROR 5")
            Assert.False(session:SubmitLine("GET #1",CancellationToken.None))
            Submit(session,"IF ERR<>54 THEN ERROR 5")
            Assert.False(session:SubmitLine("PUT #3",CancellationToken.None))
            Submit(session,"IF ERR<>54 THEN ERROR 5")
            Assert.False(session:SubmitLine("PRINT LOC(256)",CancellationToken.None))
            Submit(session,"IF ERR<>5 THEN ERROR 5")
            Assert.False(session:SubmitLine("CLOSE #1,",CancellationToken.None))
            Submit(session,"IF PEEK(VARPTR(#1))<>0 OR PEEK(VARPTR(#2))<>4 THEN ERROR 5")
            Submit(session,"FIELD 2:FIELD #2,4 AS R$:LOCK #2:UNLOCK #2:LOCK 2,TO 2:UNLOCK 2,1 TO 2:CLOSE #2")
            output:GetStringBuilder():Clear()
            Submit(session,"FILES")
            Assert.Contains("FIRST",output:ToString())
            Assert.Contains("SECOND",output:ToString())
            Submit(session,e"ENVIRON \"XSBASIC_PHASE8=1\":IF ENVIRON $(\"XSBASIC_PHASE8\")<>\"1\" THEN ERROR 5")
            Submit(session,e"ENVIRON \"XSBASIC_PHASE8=\":IF ENVIRON$(\"XSBASIC_PHASE8\")<>\"\" OR ERDEV $<>\"\" THEN ERROR 5")
            Assert.False(session:SubmitLine(e"PRINT ENVIRON$(\"\")",CancellationToken.None))
            Submit(session,"IF ERR<>5 THEN ERROR 5")
        FINALLY
            File.Delete(firstPath)
            File.Delete(secondPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ChainStartMergeDeleteAndEmptyCommonForms() AS VOID
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-chainforms-"):FullName
        VAR targetPath := Path.Combine(folder,"NEXT.BAS")
        TRY
            VAR target := BasicProgram{}
            target:TryEdit("10 ERROR 5")
            target:TryEdit("100 IF A%<>7 OR B%(1)<>8 OR C%<>0 THEN ERROR 5")
            target:TryEdit("110 END")
            BasicProgramCodec.SaveAscii(target,targetPath)
            USING VAR session := SessionIn(folder,TextWriter.Null)
            Submit(session,"10 A%=7:B%(1)=8:C%=9")
            Submit(session,e"20 CHAIN \"NEXT\",100")
            Submit(session,"30 COMMON:COMMON A%,B%()")
            Submit(session,"RUN")
            Submit(session,"IF A%<>7 OR B%(1)<>8 OR C%<>0 THEN ERROR 5")
            Submit(session,"NEW")
            Submit(session,"10 A%=7:B%(1)=8:C%=9")
            Submit(session,e"20 CHAIN MERGE \"NEXT\",100,DELETE 60-80,IGNORE")
            Submit(session,"30 COMMON A%,B%(1)")
            Submit(session,"60 ERROR 5")
            Submit(session,"80 ERROR 5")
            Submit(session,"RUN")
            Submit(session,"IF A%<>7 OR B%(1)<>8 OR C%<>0 THEN ERROR 5")
        FINALLY
            File.Delete(targetPath)
            Directory.Delete(folder)
        END TRY
    END METHOD
END CLASS
