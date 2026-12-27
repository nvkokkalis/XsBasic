USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ProgramCommandTests
    [Fact];
    PUBLIC METHOD FileAndPrinterListingsExpandSoftBreaksWhileScreenListingsRetainThem() AS VOID
        VAR filename := TemporaryBase()+".ASC"
        TRY
            USING VAR output := StringWriter{}
            VAR printers := BasicPrinters{}
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},printers}
            Submit(session,e"10 PRINT 1+\n2")
            Submit(session,"LIST")
            Assert.Equal(e"10 PRINT 1+\n2"+Environment.NewLine,output:ToString())
            Submit(session,"LIST ,"+Quoted(filename))
            VAR listing := BasicText.Encode(e"10 PRINT 1+\n\r\n2\r\n")
            Assert.Equal(BasicText.Encode(e"10 PRINT 1+\n\r\n2\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
            Submit(session,"SAVE "+Quoted(filename)+",A")
            Assert.Equal(BasicText.Encode(e"10 PRINT 1+\n\r\n2\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
            Submit(session,"LLIST")
            Assert.Equal(listing,printers:GetPort(1):GetBytes())
            Submit(session,e"LIST ,\"LPT2:\"")
            Assert.Equal(listing,printers:GetPort(2):GetBytes())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD SaveLoadAndRunFormsUseAllProgramFormats() AS VOID
        VAR basename := TemporaryBase()
        VAR binary := basename+".BAS"
        VAR ascii := basename+".ASC"
        VAR protectedFile := basename+".PRG"
        TRY
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Submit(session,e"10 PRINT \"FIRST\"")
            Submit(session,e"20 PRINT \"SECOND\":END")
            Submit(session,"SAVE "+Quoted(basename)+e":PRINT \"SAVED\"")
            Submit(session,"SAVE "+Quoted(ascii)+e",A:PRINT \"SKIPPED\"")
            Submit(session,"SAVE "+Quoted(protectedFile)+e",P:PRINT \"PROTECTED\"")
            Assert.Equal("SAVED"+Environment.NewLine+"PROTECTED"+Environment.NewLine,output:ToString())
            Assert.Equal((BYTE)0xFF,File.ReadAllBytes(binary)[0])
            Assert.Equal(BasicText.Encode(e"10 PRINT \"FIRST\"\r\n20 PRINT \"SECOND\":END\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(ascii))
            Assert.Equal((BYTE)0xFE,File.ReadAllBytes(protectedFile)[0])
            output:GetStringBuilder():Clear()
            Submit(session,"NEW")
            Submit(session,"A=42")
            Submit(session,"LOAD "+Quoted(basename)+e":PRINT \"SKIPPED\"")
            Submit(session,"PRINT A")
            Submit(session,"RUN 20 EXTRA TEXT")
            Submit(session,"F$="+Quoted(basename))
            Submit(session,e"RUN F$+\".PRG\",R:PRINT \"SKIPPED\"")
            Submit(session,"RUN "+Quoted(ascii))
            Submit(session,"LOAD "+Quoted(ascii)+e",R:PRINT \"SKIPPED\"")
            VAR nl := Environment.NewLine
            Assert.Equal(" 0 "+nl+"SECOND"+nl+"FIRST"+nl+"SECOND"+nl+"FIRST"+nl+"SECOND"+nl+"FIRST"+nl+"SECOND"+nl,output:ToString())
        FINALLY
            File.Delete(binary)
            File.Delete(ascii)
            File.Delete(protectedFile)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD MergeReplaysEditsAndFailedImportsPreserveTheProgram() AS VOID
        VAR filename := TemporaryBase()+".BAS"
        TRY
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Submit(session,e"10 PRINT \"OLD\"")
            Submit(session,e"20 PRINT \"DELETE\"")
            Submit(session,e"30 PRINT \"KEEP\"")
            Submit(session,"A=42")
            File.WriteAllBytes(filename,BasicText.Encode(e"10 PRINT \"NEW\"\r\n20\r\n40 PRINT \"LAST\"\r\n"+((CHAR)26):ToString()))
            Submit(session,"MERGE "+Quoted(filename)+e":PRINT \"IGNORED\"")
            Submit(session,"PRINT A")
            Submit(session,"RUN")
            VAR nl := Environment.NewLine
            Assert.Equal(" 0 "+nl+"NEW"+nl+"KEEP"+nl+"LAST"+nl,output:ToString())
            output:GetStringBuilder():Clear()
            File.WriteAllBytes(filename,BasicText.Encode(e"10 PRINT \"INVALID\"\r\nPRINT 2\r\n"))
            Assert.False(session:SubmitLine("MERGE "+Quoted(filename),CancellationToken.None))
            Assert.False(session:SubmitLine("LOAD "+Quoted(filename),CancellationToken.None))
            File.WriteAllBytes(filename,<BYTE>{0xFF,0,0,0x1A})
            Assert.False(session:SubmitLine("MERGE "+Quoted(filename),CancellationToken.None))
            Submit(session,"RUN")
            Assert.Equal("Direct statement in file"+nl+"Direct statement in file"+nl+"Bad file mode"+nl+"NEW"+nl+"KEEP"+nl+"LAST"+nl,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedCommandSavesPreserveBothProtectionAndDestination() AS VOID
        VAR basename := TemporaryBase()
        VAR protectedFile := basename+".PRG"
        VAR otherFile := basename+".BAS"
        TRY
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Submit(session,"10 PRINT 1")
            Submit(session,"SAVE "+Quoted(protectedFile)+",P")
            Submit(session,"LOAD "+Quoted(protectedFile))
            File.WriteAllBytes(otherFile,<BYTE>{1,2,3})
            Assert.False(session:SubmitLine("SAVE "+Quoted(otherFile),CancellationToken.None))
            Assert.False(session:SubmitLine("SAVE "+Quoted(otherFile)+",A",CancellationToken.None))
            Assert.False(session:SubmitLine("MERGE "+Quoted(otherFile),CancellationToken.None))
            Assert.False(session:SubmitLine("AUTO 10",CancellationToken.None))
            Assert.Equal(<BYTE>{1,2,3},File.ReadAllBytes(otherFile))
            Submit(session,"SAVE "+Quoted(otherFile)+",P")
            Assert.Equal(File.ReadAllBytes(protectedFile),File.ReadAllBytes(otherFile))
            Assert.True(BasicProgramCodec.Load(otherFile):IsProtected)
            Submit(session,"RUN")
            Assert.EndsWith(" 1 "+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(protectedFile)
            File.Delete(otherFile)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ListingRangesUseFileAndPrinterDestinationsAndUpdateDot() AS VOID
        VAR filename := TemporaryBase()
        TRY
            USING VAR output := StringWriter{}
            VAR printers := BasicPrinters{}
            VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},printers}
            Submit(session,e"10 PRINT \"ONE\"")
            Submit(session,e"20\tPRINT \"é\"")
            Submit(session,e"30 PRINT \"THREE\"")
            Submit(session,"LIST -20,"+Quoted(filename+".")+e" GARBAGE:PRINT \"IGNORED\"")
            Assert.Equal(BasicText.Encode(e"10 PRINT \"ONE\"\r\n20\tPRINT \"é\"\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
            Assert.Equal("",output:ToString())
            Submit(session,"LIST .")
            Assert.Contains("é",output:ToString())
            Assert.DoesNotContain("THREE",output:ToString())
            Submit(session,e"LIST 30-,\"LPT2:\"")
            Assert.Equal(e"30 PRINT \"THREE\"\r\n",BasicText.Decode(printers:GetPort(2):GetBytes()))
            Submit(session,"LLIST .")
            Assert.Equal(e"30 PRINT \"THREE\"\r\n",BasicText.Decode(printers:GetPort(1):GetBytes()))
            Submit(session,"LIST ,"+Quoted(filename+"."))
            Assert.Equal(BasicText.Encode(e"10 PRINT \"ONE\"\r\n20\tPRINT \"é\"\r\n30 PRINT \"THREE\"\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
            output:GetStringBuilder():Clear()
            Submit(session,"LIST 30-10")
            Assert.Equal("",output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD FileCommandErrorsUseBasicNumbersAndValidateOptionsFirst() AS VOID
        VAR filename := TemporaryBase()+".BAS"
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.False(session:SubmitLine("LOAD 5",CancellationToken.None))
        Assert.False(session:SubmitLine(e"SAVE \"\"",CancellationToken.None))
        Assert.False(session:SubmitLine("LOAD "+Quoted(filename),CancellationToken.None))
        Assert.False(session:SubmitLine(e"SAVE \"bad?name\"",CancellationToken.None))
        Assert.False(session:SubmitLine("LOAD "+Quoted(filename)+",P",CancellationToken.None))
        Assert.False(session:SubmitLine("SAVE "+Quoted(filename)+",Z",CancellationToken.None))
        Assert.False(File.Exists(filename))
        VAR nl := Environment.NewLine
        Assert.Equal("Type mismatch"+nl+"Bad file number"+nl+"File not found"+nl+"Bad file name"+nl+"Syntax error"+nl+"Syntax error"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NumberedEditsClearVariablesAndInvalidateContinuation() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Submit(session,"10 A=7:STOP:PRINT A")
        Submit(session,"RUN")
        Submit(session,"20 END")
        Submit(session,"PRINT A")
        Assert.False(session:SubmitLine("CONT",CancellationToken.None))
        Assert.Equal("Break in 10"+Environment.NewLine+" 0 "+Environment.NewLine+"Can't continue"+Environment.NewLine,output:ToString())
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD Quoted(text AS STRING) AS STRING
        RETURN e"\""+text+e"\""
    END METHOD

    PRIVATE STATIC METHOD TemporaryBase() AS STRING
        RETURN Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
    END METHOD
END CLASS
