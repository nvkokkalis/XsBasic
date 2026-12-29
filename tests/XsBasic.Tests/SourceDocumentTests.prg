USING System
USING System.IO
USING System.Linq
USING System.Text
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SourceDocumentTests
    [Fact];
    PUBLIC METHOD FullDocumentEditsReplaceLinesAndRetainUnchangedBinaryConstants() AS VOID
        // The first double has a low mantissa byte that its listing rounds
        // away. Editing another line must retain the stored numeric payload.
        VAR bytes := Convert.FromHexString("FF01000A004123E71F010000000000008100FFFF140091204123EA1F0000000000000081E6112C0F1A000000")
        VAR program := BasicProgramCodec.Load(bytes,NULL)
        VAR document := BasicSourceDocument{program}
        Assert.StartsWith(e"10 A#=1#\r\n",document:Text)
        VAR draft := document:Parse(e"30 END\n10 A#=1#\r\n20 PRINT 2\r\n40\r\n\r\n")
        Assert.Equal(<INT>{10,20,30},draft:Program:Lines:Select({entry => entry:Number}):ToArray())
        Assert.Equal(program:GetLine(10):Encoded,draft:Program:GetLine(10):Encoded)
        Assert.Equal("PRINT 2",draft:Program:GetLine(20):Source)
        Assert.Equal("END",draft:Program:GetLine(30):Source)
        Assert.Null(program:GetLine(30))
        Assert.True(BasicSourceDraft.SameTokens(program,document:Parse(document:Text):Program))
        VAR removed := document:Parse("20 PRINT 3")
        Assert.Null(removed:Program:GetLine(10))
        Assert.Equal("PRINT 3",removed:Program:GetLine(20):Source)
    END METHOD

    [Fact];
    PUBLIC METHOD VariableCodePageAndControlEscapesPreserveLogicalSourceBytes() AS VOID
        VAR mapping := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".ucp")
        VAR filename := Path.ChangeExtension(mapping,".bas")
        TRY
            File.WriteAllText(mapping,e"80:0391\n82:241B\n83:0391\n",Encoding.ASCII)
            VAR page := BasicCodePage.LoadMap(mapping)
            VAR value := page:Decode(<BYTE>{0x80,0x81,0x82,0x83,10})
            VAR program := BasicProgram{page}
            Assert.True(program:TryEdit(e"10 PRINT \""+value+e"\""))
            VAR document := BasicSourceDocument{program}
            Assert.Equal(e"10 PRINT \"Α␛81␛82␛83␛0A\"\r\n",document:Text)
            VAR draft := document:Parse(document:Text:TrimEnd((CHAR)13,(CHAR)10)+":END")
            Assert.Equal(e"PRINT \""+value+e"\":END",draft:Program:GetLine(10):Source)
            Assert.Same(page,draft:CodePage)
            draft:Save(filename,BasicProgramFormat.Ascii)
            Assert.Equal(page:Encode(e"10 PRINT \""+value:Replace(e"\n",e"\n\r\n")+e"\":END\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(filename))
            VAR opened := BasicSourceDocument.Open(filename,page)
            Assert.Equal(BasicProgramFormat.Ascii,opened:Format)
            Assert.Equal(document:Text:TrimEnd((CHAR)13,(CHAR)10)+e":END\r\n",opened:Text)
        FINALLY
            File.Delete(mapping)
            File.Delete(filename)
        END TRY
    END METHOD

    [Theory];
    [InlineData(737,130,225,170)];
    [InlineData(851,166,155,237)];
    [InlineData(869,166,155,237)];
    PUBLIC METHOD LocalizedFilesOpenEditAndSaveBothReadableFormats(number AS INT, first AS INT, second AS INT, third AS INT) AS VOID
        VAR page := BasicCodePage.Get(number)
        VAR value := page:Decode(<BYTE>{(BYTE)first,(BYTE)second,(BYTE)third})
        VAR document := BasicSourceDocument{BasicProgram{page}}
        VAR draft := document:Parse(e"10 PRINT \""+value+e"\"\n20 END")
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized}
                VAR fingerprint := draft:Save(filename,format)
                VAR opened := BasicSourceDocument.Open(filename,page)
                Assert.Equal(format,opened:Format)
                Assert.Equal(fingerprint,opened:FileHash)
                Assert.Equal(Path.GetFullPath(filename),opened:FilePath)
                Assert.Contains(value,opened:Text)
                VAR parsed := opened:Parse(opened:Text)
                Assert.True(BasicSourceDraft.SameTokens(draft:Program,parsed:Program))
                Assert.Contains((BYTE)second,parsed:Program:GetLine(10):Encoded)
            NEXT
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD TokenizedSaveRetainsNumericPayloadAndAsciiRequiresExplicitCanonicalization() AS VOID
        VAR bytes := Convert.FromHexString("FF01000A004123E71F010000000000008100FFFF140091204123EA1F0000000000000081E6112C0F1A000000")
        VAR program := BasicProgramCodec.Load(bytes,NULL)
        VAR document := BasicSourceDocument{program}
        VAR draft := document:Parse(document:Text)
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            draft:Save(filename,BasicProgramFormat.Tokenized)
            VAR original := File.ReadAllBytes(filename)
            Assert.True(BasicSourceDraft.SameTokens(program,BasicProgramCodec.Load(filename)))
            Assert.Throws<BasicSourceCanonicalizationException>({ => draft:Save(filename,BasicProgramFormat.Ascii) })
            Assert.Equal(original,File.ReadAllBytes(filename))
            draft:Save(filename,BasicProgramFormat.Ascii,TRUE)
            VAR restored := BasicProgramCodec.Load(filename)
            Assert.Equal(program:GetLine(10):Source,restored:GetLine(10):Source)
            Assert.False(BasicSourceDraft.SameTokens(program,restored))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD UnchangedBinaryControlLiteralIsPreservedAndCannotBeTruncatedByAnAsciiSave() AS VOID
        VAR program := BasicProgramCodec.Load(Convert.FromHexString("FF01000A009120FF9528221A22290000001A"),NULL)
        VAR document := BasicSourceDocument{program}
        Assert.Contains("␛1A",document:Text)
        VAR draft := document:Parse(document:Text)
        Assert.True(BasicSourceDraft.SameTokens(program,draft:Program))
        Assert.Throws<BasicSourceException>({ => document:Parse(document:Text:TrimEnd((CHAR)13,(CHAR)10)+":END") })
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            draft:Save(filename,BasicProgramFormat.Tokenized)
            VAR original := File.ReadAllBytes(filename)
            Assert.Throws<BasicSourceException>({ => draft:Save(filename,BasicProgramFormat.Ascii,TRUE) })
            Assert.Equal(original,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Theory];
    [InlineData("10 PRINT 2")];
    [InlineData("PRINT 2")];
    [InlineData("65530 END")];
    [InlineData(e"20 PRINT \"\u0391\"")];
    [InlineData(e"20 PRINT \"␛GG\"")];
    [InlineData(e"20 PRINT \"␛0D\"")];
    PUBLIC METHOD InvalidSourceIdentifiesThePhysicalRowAndRetainsTheOriginalProgram(secondRow AS STRING) AS VOID
        VAR program := BasicProgram{}
        program:TryEdit("10 END")
        VAR document := BasicSourceDocument{program}
        VAR failure := Assert.Throws<BasicSourceException>({ => document:Parse(e"10 END\r\n"+secondRow) })
        Assert.Equal(2,failure:Row)
        Assert.True(failure:Column >= 1)
        Assert.Equal("END",program:GetLine(10):Source)
        Assert.Single(program:Lines)
    END METHOD

    [Fact];
    PUBLIC METHOD SourceLimitsCountDecodedBytesInsteadOfVisibleEscapeCharacters() AS VOID
        VAR document := BasicSourceDocument{BasicProgram{}}
        VAR row := "10 REM "+String.Concat(Enumerable.Repeat("␛0A",248))
        Assert.Equal(248,document:Parse(row):Program:GetLine(10):Source:Count({character => character == (CHAR)10}))
        Assert.Equal(1,Assert.Throws<BasicSourceException>({ => document:Parse(row+"A") }):Row)
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedSourceCannotBeCapturedOrOpened() AS VOID
        VAR program := BasicProgram{}
        program:TryEdit("10 END")
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.@@Protected)
            VAR protectedProgram := BasicProgramCodec.Load(filename)
            Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicSourceDocument{protectedProgram} }):Code)
            Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicSourceDocument.Open(filename,BasicCodePage.Default) }):Code)
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD SyntaxSpansMapGuestTokensBackToLocalizedAndEscapedDisplayText() AS VOID
        VAR document := BasicSourceDocument{BasicProgram{BasicCodePage.Get(737)}}
        VAR row := e"10 PRINT \"Α␛0A\" ' comment"
        VAR spans := document:SyntaxSpans(row)
        VAR keyword := Assert.Single(spans:Where({span => span:Kind == BasicTokenKind.Keyword .AND. row:Substring(span:Position,span:Length) == "PRINT"}))
        Assert.Equal(3,keyword:Position)
        VAR literal := Assert.Single(spans:Where({span => span:Kind == BasicTokenKind.StringLiteral}))
        Assert.Equal(e"\"Α␛0A\"",row:Substring(literal:Position,literal:Length))
        Assert.Contains(spans,{span => span:Kind == BasicTokenKind.Comment})
        Assert.Empty(document:SyntaxSpans(e"20 PRINT \"␛"))
    END METHOD
END CLASS
