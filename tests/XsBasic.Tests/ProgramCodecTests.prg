USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ProgramCodecTests
    [Fact];
    PUBLIC METHOD AsciiImportsReplayNormalizedEmptyNumberedEdits() AS VOID
        VAR filename := TemporaryPath()
        TRY
            VAR discarded := BasicText.Decode(<BYTE>{130})
            File.WriteAllBytes(filename,BasicText.Encode(e"10 PRINT 7\r\n10 "+discarded+e"\r\n20 END\r\n"+((CHAR)26):ToString()))
            VAR program := BasicProgramCodec.Load(filename)
            Assert.Null(program:GetLine(10))
            Assert.Equal("END",program:GetLine(20):Source)
            File.WriteAllBytes(filename,BasicText.Encode(e"10 "+discarded+e"\r\n"+((CHAR)26):ToString()))
            Assert.Equal(8,Assert.Throws<BasicRuntimeException>({ => BasicProgramCodec.Load(filename) }):Code)
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Theory];
    [InlineData(e"\n",TRUE)];
    [InlineData(e"\n\r",TRUE)];
    [InlineData(e"\n\r\n",TRUE)];
    [InlineData(e"\n\r\n",FALSE)];
    PUBLIC METHOD DosContinuedLinesAreOneLogicalRecord(continuation AS STRING, explicitEof AS LOGIC) AS VOID
        // DSKCHI ignores the CR after a soft LF. OUTCH2 emits LF CR LF;
        // devices with CR-only output may omit its following LF.
        VAR filename := TemporaryPath()
        TRY
            VAR source := "10 PRINT 1+"+continuation+e"2\r\n20 IF 1 THEN"+continuation+e"40\r\n30 ERROR 5\r\n40 PRINT \"OK\"\r\n50 END\r\n"
            IF explicitEof
                source += ((CHAR)26):ToString()+"UNREAD"
            ENDIF
            File.WriteAllBytes(filename,BasicText.Encode(source))
            VAR program := BasicProgramCodec.Load(filename)
            Assert.Equal(e"PRINT 1+\n2",program:GetLine(10):Source)
            Assert.Equal(e"IF 1 THEN\n40",program:GetLine(20):Source)
            Assert.Null(program:GetLine(2))
            Assert.Equal(e"PRINT \"OK\"",program:GetLine(40):Source)
            USING VAR output := StringWriter{}
            USING VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal(" 3 "+Environment.NewLine+"OK"+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiListingSerializesSoftBreaksAndRoundTripsLogicalBytes() AS VOID
        VAR program := BasicProgram{}
        Assert.True(program:TryEdit(e"10 PRINT \"A\nB\""))
        Assert.True(program:TryEdit(e"20 REM before\n\nAfter"))
        Assert.True(program:TryEdit(e"30 REM trailing\n"))
        Assert.True(program:TryEdit("40 END"))
        VAR filename := TemporaryPath()
        TRY
            // OUTCH2's expansion occurs before each hard CR/LF ending.
            VAR expected := BasicText.Encode(e"10 PRINT \"A\n\r\nB\"\r\n20 REM before\n\r\n\n\r\nAfter\r\n30 REM trailing\n\r\n\r\n40 END\r\n"+((CHAR)26):ToString())
            BasicProgramCodec.SaveAscii(program,filename)
            Assert.Equal(expected,File.ReadAllBytes(filename))
            VAR loaded := BasicProgramCodec.Load(filename)
            FOREACH entry AS BasicProgramLine IN program:Lines
                Assert.Equal(entry:Source,loaded:GetLine(entry:Number):Source)
            NEXT
            BasicProgramCodec.SaveAscii(loaded,filename)
            Assert.Equal(expected,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiLogicalLineLimitCountsDecodedContinuationBytes() AS VOID
        VAR filename := TemporaryPath()
        TRY
            VAR prefix := "10 REM "+String{'X',246}
            VAR source := prefix+e"\n\r\nY"
            File.WriteAllBytes(filename,BasicText.Encode(source+e"\r\n"+((CHAR)26):ToString()))
            Assert.Equal(String{'X',246}+e"\nY",BasicProgramCodec.Load(filename):GetLine(10):Source:Substring(4))
            File.WriteAllBytes(filename,BasicText.Encode(source+e"Z\r\n"+((CHAR)26):ToString()))
            Assert.Equal(23,Assert.Throws<BasicRuntimeException>({ => BasicProgramCodec.Load(filename) }):Code)
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD MixedModernLineEndingsRetainNumberedDeletesAndColonStatements() AS VOID
        VAR filename := TemporaryPath()
        TRY
            File.WriteAllBytes(filename,BasicText.Encode(e"10 PRINT \"A\"\r\n20 PRINT \"DELETE\"\n20\r\n30 :PRINT \"B\"\n40 END\r\n"))
            VAR program := BasicProgramCodec.Load(filename)
            Assert.Null(program:GetLine(20))
            Assert.Equal(e":PRINT \"B\"",program:GetLine(30):Source)
            USING VAR output := StringWriter{}
            USING VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal("A"+Environment.NewLine+"B"+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD TokenizedFileMatchesReferenceBytes() AS VOID
        // Independent record fixture using the later technical reference's
        // token table, GWMAIN LINRES and the default 126E first link address.
        VAR program := BasicProgram{}
        program:TryEdit("10 ? 0,10,26,256,&hffff,&o10,1!,1#")
        program:TryEdit("20 IF A=1 THEN 40 ELSE 10")
        program:TryEdit(e"30 DATA \"é\",x:REM Hi")
        program:TryEdit(e"40 WHILE A:PRINT TAB(2);LEFT$(\"Ab\",1):WEND")
        VAR expected := Convert.FromHexString("FF97120A009120112C1B2C0F1A2C1C00012C0CFFFF2C0B08002C1D000000812C1F000000000000008100AE1214008B2041E71220CD200E2800203AA1200E0A0000BF121E0084202282222C783A8F20486900DB122800B1E920413A9120CE13293BFF8128224162222C12293AB20000001A")
        VAR filename := TemporaryPath()
        TRY
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.Tokenized)
            Assert.Equal(expected,File.ReadAllBytes(filename))
            VAR loaded := BasicProgramCodec.Load(filename)
            Assert.Equal("PRINT 0,10,26,256,&HFFFF,&O10,1!,1#",loaded:GetLine(10):Source)
            Assert.Equal("IF A=1 THEN 40 ELSE 10",loaded:GetLine(20):Source)
            Assert.Equal(e"DATA \"é\",x:REM Hi",loaded:GetLine(30):Source)
            Assert.Equal(e"WHILE A:PRINT TAB(2);LEFT$(\"Ab\",1):WEND",loaded:GetLine(40):Source)
            BasicProgramCodec.Save(loaded,filename,BasicProgramFormat.Tokenized)
            Assert.Equal(expected,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryImportIgnoresOldLinksAndRetainsMbfPayloads() AS VOID
        // Relocated link values are ignored by LINKER. The second line
        // contains byte-valued 26 (1A), not a DOS end-of-file marker.
        VAR filename := TemporaryPath()
        VAR bytes := Convert.FromHexString("FF01000A004123E71F010000000000008100FFFF140091204123EA1F0000000000000081E6112C0F1A000000")
        TRY
            File.WriteAllBytes(filename,bytes)
            VAR program := BasicProgramCodec.Load(filename)
            Assert.Equal("A#=1#",program:GetLine(10):Source)
            Assert.Equal(<BYTE>{1,0,0,0,0,0,0,129},program:GetLine(10):Tokens[2]:LiteralValue:Floating:ToBytes())
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.StartsWith("-1 ",output:ToString())
            Assert.Contains(" 26 ",output:ToString())
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.Tokenized)
            VAR saved := File.ReadAllBytes(filename)
            Assert.Equal((BYTE)0x7F,saved[1])
            Assert.Equal((BYTE)0x12,saved[2])
            Assert.Equal((BYTE)0x1A,saved[saved:Length-1])
            Assert.Equal(program:GetLine(10):Tokens[2]:LiteralValue:Floating:ToBytes(),BasicProgramCodec.Load(filename):GetLine(10):Tokens[2]:LiteralValue:Floating:ToBytes())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedFixtureAndHistoricalEofVariants() AS VOID
        // GIODSK PENCOD with the reversed EXPCN/LOGP coefficient indexes,
        // using the hand-specified FF 76 12 0A 00 91 20 12 00 00 00 1A record.
        VAR filename := TemporaryPath()
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 PRINT 1")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            Assert.Equal(Convert.FromHexString("FEE9A9BF54E212ADF189F9731A"),File.ReadAllBytes(filename))
            Assert.False(program:IsProtected)
            FOREACH fixture AS STRING IN <STRING>{"FEE9A9BF54E212ADF189F9731A","FEE9A9BF54E212ADF189F91A","FEE9A9BF54E212ADF189F973","FEE9A9BF54E212ADF189F9"}
                File.WriteAllBytes(filename,Convert.FromHexString(fixture))
                VAR loaded := BasicProgramCodec.Load(filename)
                Assert.True(loaded:IsProtected)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => loaded:GetLine(10) }):Code)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => loaded:Following(-1) }):Code)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => loaded:TryEdit("10 PRINT 2") }):Code)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicProgramCodec.SaveAscii(loaded,filename) }):Code)
                Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicProgramCodec.Save(loaded,filename,BasicProgramFormat.Tokenized) }):Code)
                Assert.Equal(Convert.FromHexString(fixture),File.ReadAllBytes(filename))
                USING VAR output := StringWriter{}
                VAR session := BasicSession{output}
                Assert.True(session:RunFile(filename,CancellationToken.None))
                Assert.Equal(" 1 "+Environment.NewLine,output:ToString())
                BasicProgramCodec.Save(loaded,filename,BasicProgramFormat.@@Protected)
                Assert.Equal(Convert.FromHexString("FEE9A9BF54E212ADF189F9731A"),File.ReadAllBytes(filename))
            NEXT
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedLongRecordMatchesTheReferenceCounterCycles() AS VOID
        // PENCOD's two descending counters restart independently. This
        // fixture crosses the combined 143-byte cycle in a literal remark.
        VAR filename := TemporaryPath()
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 REM "+String{'X',150})
            VAR expected := Convert.FromHexString("FE54A8BF54DC12F749316131CADA2FC7ED1ADFAB4EBB0CD45B6EC2CB6525FB665D6F3A741C438E6007C09C0D47D819FE08F8E146BDBE42BDA831206D1EE63C3CFB479FE1E75055FC8BD60791C6DEDE0915BFACB3386A6B01AC5DC6129DF55D68528D9C4E74D491DEF27B2DB8DDB4B01736BCA8713C329A944A002FD8DF4E5846B1D9976CB5E9A807AC3BAC9CA7182BB207DF0DFC234AF749316131CADAA70F65501A")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            Assert.Equal(expected,File.ReadAllBytes(filename))
            VAR loaded := BasicProgramCodec.Load(filename)
            BasicProgramCodec.Save(loaded,filename,BasicProgramFormat.@@Protected)
            Assert.Equal(expected,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryStringMayContainTheDosEofCharacter() AS VOID
        VAR filename := TemporaryPath()
        TRY
            // PRINT ASC("<1A>") with a relocated link. A byte inside a
            // quoted literal is data even when it equals the EOF marker.
            File.WriteAllBytes(filename,Convert.FromHexString("FF01000A009120FF9528221A22290000001A"))
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal(" 26 "+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedProgramRunsDataAndBranchesWithoutExposingSource() AS VOID
        VAR filename := TemporaryPath()
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 READ A: GOTO 30")
            program:TryEdit("20 DATA 7")
            program:TryEdit("30 PRINT A:END")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            USING VAR output := StringWriter{}
            VAR session := BasicSession{output}
            Assert.True(session:RunFile(filename,CancellationToken.None))
            Assert.Equal(" 7 "+Environment.NewLine,output:ToString())
            Assert.False(session:SubmitLine("LIST",CancellationToken.None))
            Assert.False(session:SubmitLine("EDIT 10",CancellationToken.None))
            Assert.False(session:SubmitLine("10 PRINT 0",CancellationToken.None))
            Assert.True(session:SubmitLine("RUN",CancellationToken.None))
            Assert.True(session:SubmitLine("NEW",CancellationToken.None))
            Assert.True(session:SubmitLine("10 PRINT 2",CancellationToken.None))
            Assert.True(session:SubmitLine("LIST",CancellationToken.None))
            Assert.Contains("10 PRINT 2",output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedSyntaxErrorReturnsToPromptWithoutSource() AS VOID
        VAR filename := TemporaryPath()
        TRY
            VAR program := BasicProgram{}
            program:TryEdit("10 LET A")
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            USING VAR input := StringReader{e"SYSTEM\n"}
            USING VAR output := StringWriter{}
            VAR runner := BasicInteractiveRunner{BasicTextTerminal{input,output}}
            runner:Run(filename,CancellationToken.None)
            Assert.Contains("Syntax error in 10",output:ToString())
            Assert.Contains("Ok",output:ToString())
            Assert.DoesNotContain("10 LET A",output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Theory];
    [InlineData("FF")];
    [InlineData("FF01000A00911D0000")];
    [InlineData("FF01000A00FD00000000")];
    [InlineData("FF01000A00910D0012000000")];
    [InlineData("FF01000A00810001000A0081000000")];
    [InlineData("FF000041")];
    [InlineData("FE")];
    PUBLIC METHOD MalformedBinaryFilesRaiseBadFileMode(hexBytes AS STRING) AS VOID
        VAR filename := TemporaryPath()
        TRY
            File.WriteAllBytes(filename,Convert.FromHexString(hexBytes))
            Assert.Equal(54,Assert.Throws<BasicRuntimeException>({ => BasicProgramCodec.Load(filename) }):Code)
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD EmptyBinaryProgramsRoundTrip() AS VOID
        VAR filename := TemporaryPath()
        TRY
            VAR program := BasicProgram{}
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.Tokenized)
            Assert.Equal(<BYTE>{0xFF,0,0,0x1A},File.ReadAllBytes(filename))
            Assert.Empty(BasicProgramCodec.Load(filename):Lines)
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            USING VAR output := StringWriter{}
            Assert.True(BasicSession{output}:RunFile(filename,CancellationToken.None))
            Assert.Equal("",output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD TemporaryPath() AS STRING
        RETURN Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
    END METHOD
END CLASS
