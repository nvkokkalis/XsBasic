USING System
USING System.Collections.Generic
USING System.IO
USING System.Text
USING System.Threading
USING System.Threading.Tasks
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS CodePageTests
    [Fact];
    PUBLIC METHOD EveryListedCodePagePreservesAllByteValues() AS VOID
        VAR bytes := BYTE[]{256}
        FOR VAR index := 0 UPTO 255
            bytes[index] := (BYTE)index
        NEXT
        Assert.True(BasicCodePage.Available:Length >= 57)
        LOCAL previous := 0 AS INT
        FOREACH page AS BasicCodePage IN BasicCodePage.Available
            Assert.True(page:Number > previous)
            previous := page:Number
            Assert.Same(page,BasicCodePage.Get(page:Number))
            Assert.Same(page,BasicCodePage.Parse(page:Name))
            FOREACH aliasName AS STRING IN page:Aliases
                Assert.Same(page,BasicCodePage.Parse(aliasName))
            NEXT
            VAR text := page:Decode(bytes)
            Assert.Equal(256,text:Length)
            FOR VAR index := 0 UPTO 127
                Assert.Equal((CHAR)index,text[index])
            NEXT
            Assert.Equal(bytes,page:Encode(text))
            USING VAR stream := MemoryStream{}
            BEGIN USING VAR writer := StreamWriter{stream,page:DosEncoding,128,TRUE}
                writer:Write(text)
            END USING
            Assert.Equal(bytes,stream:ToArray())
            stream:Position := 0
            USING VAR reader := StreamReader{stream,page:DosEncoding,FALSE,128,TRUE}
            Assert.Equal(text,reader:ReadToEnd())
        NEXT
        Assert.Same(BasicCodePage.Default,BasicSessionOptions{}:CodePage)
        Assert.Equal(437,BasicCodePage.Default:Number)
    END METHOD

    [Fact];
    PUBLIC METHOD GreekMappingsUseTheirPublishedByteValues() AS VOID
        VAR greek := e"\u0391\u03B1\u03AC\u03C2"
        Assert.Equal(<BYTE>{0x80,0x98,0xE1,0xAA},BasicCodePage.Get(737):Encode(greek))
        Assert.Equal(<BYTE>{0xA4,0xD6,0x9B,0xED},BasicCodePage.Get(851):Encode(greek))
        Assert.Equal(<BYTE>{0xA4,0xD6,0x9B,0xED},BasicCodePage.Get(869):Encode(greek))
        Assert.Equal(<BYTE>{0xC1,0xE1,0xDC,0xF2},BasicCodePage.Get(1253):Encode(greek))
        Assert.Equal(<BYTE>{0xC1,0xE1,0xDC,0xF2},BasicCodePage.Get(28597):Encode(greek))
        Assert.Equal(e"\u00C7",BasicCodePage.Get(851):Decode(<BYTE>{0x80}))
        Assert.Equal(e"\u0109",BasicCodePage.Get(853):Decode(<BYTE>{0x86}))
        Assert.Equal(e"\u05D0",BasicCodePage.Get(856):Decode(<BYTE>{0x80}))
        Assert.Same(BasicCodePage.Get(737),BasicCodePage.Parse("437g"))
        Assert.Same(BasicCodePage.Get(28597),BasicCodePage.Parse("elot-928"))
        Assert.Throws<ArgumentException>({ => BasicCodePage.Parse("932") })
        Assert.Throws<ArgumentException>({ => BasicCodePage.Parse("65001") })
        Assert.Throws<ArgumentException>({ => BasicCodePage.Get(0) })
        Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicCodePage.Get(737):Encode(e"\u4E00") }):Code)
    END METHOD

    [Fact];
    PUBLIC METHOD HostSelectionAndListingUseTheSameCatalog() AS VOID
        VAR listing := BasicCodePage.CatalogText()
        Assert.Contains("(default)",listing)
        Assert.Contains("--codepage-file",listing)
        FOREACH page AS BasicCodePage IN BasicCodePage.Available
            Assert.Contains(page:Name,listing)
            VAR selected := BasicHostOptions{<STRING>{"--codepage",page:Name}}
            Assert.Same(page,selected:SessionOptions:CodePage)
        NEXT
        Assert.True(BasicHostOptions{<STRING>{"--list-codepages"}}:ListCodePages)
        Assert.Same(BasicCodePage.Get(737),BasicHostOptions{<STRING>{"--codepage=437g"}}:SessionOptions:CodePage)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--codepage"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--codepage=932"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--codepage","737","--codepage-file","test.ucp"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--list-codepages","program.bas"}} })
    END METHOD

    [Fact];
    PUBLIC METHOD CustomMappingsPreserveAliasesAndUndefinedBytes() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".ucp")
        TRY
            File.WriteAllText(filename,e"# Greek example\n01:263A\n80:0391\n81:0391\n82:03B1\n",Encoding.UTF8)
            VAR page := BasicCodePage.LoadMap(filename)
            VAR selected := BasicHostOptions{<STRING>{"--codepage-file",filename}}:SessionOptions:CodePage
            Assert.Equal(<BYTE>{0x80},selected:Encode(e"\u0391"))
            VAR bytes := <BYTE>{1,0x80,0x81,0x82,0x83}
            VAR text := page:Decode(bytes)
            Assert.Equal(5,text:Length)
            Assert.Equal(bytes,page:Encode(text))
            Assert.Equal(<BYTE>{0x80},page:Encode(e"\u0391"))
            Assert.Equal(e"\u0001\u0391\u0391\u03B1\uFFFD",page:DecodeDisplay(bytes))
            File.WriteAllText(filename,e"41:0391\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"80:0391\n80:0392\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"80:D800\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"8080:0391\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD LocalizedFontsUsePublishedMasksAndPreserveAscii() AS VOID
        VAR page := BasicCodePage.Get(737)
        Assert.Equal(0xFC,BasicVideoProfile.Cga:GetMode(0,80,page):Font:RowMask(0x82,0))
        Assert.Equal(0xFE,BasicVideoProfile.Ega:GetMode(0,80,page):Font:RowMask(0x82,2))
        Assert.Equal(0xFE,BasicVideoProfile.Mda:GetMode(0,80,page):Font:RowMask(0x82,2))
        Assert.Equal(0x1FC,BasicVideoProfile.EgaMono:GetMode(0,80,page):Font:RowMask(0x82,2))
        FOREACH selected AS BasicCodePage IN BasicCodePage.Available
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Cga,BasicVideoProfile.Ega,BasicVideoProfile.Mda,BasicVideoProfile.EgaMono}
                VAR original := profile:GetMode(0,80):Font
                VAR localized := profile:GetMode(0,80,selected):Font
                FOR VAR code := 0 UPTO 127
                    FOR VAR row := 0 UPTO original:Height-1
                        Assert.Equal(original:RowMask((BYTE)code,row),localized:RowMask((BYTE)code,row))
                    NEXT
                NEXT
            NEXT
        NEXT
        // Thai is outside the Oldschool Plus alphabet and uses Unifont.
        VAR thai := BasicVideoProfile.Cga:GetMode(0,80,BasicCodePage.Get(874)):Font
        VAR ink := 0
        FOR VAR row := 0 UPTO thai:Height-1
            ink := ink | thai:RowMask(0xA1,row)
        NEXT
        Assert.NotEqual(0,ink)
    END METHOD

    [Fact];
    PUBLIC METHOD GreekEgaFontRamAndGraphicsUseTheSameSelectedGlyph() AS VOID
        VAR page := BasicCodePage.Get(737)
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega,page}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 0:KEY OFF:DEF SEG=&HA000:OUT &H3C4,2:OUT &H3C5,4:OUT &H3C4,4:OUT &H3C5,7:OUT &H3CE,4:OUT &H3CF,2:OUT &H3CE,5:OUT &H3CF,0:OUT &H3CE,6:OUT &H3CF,4",cancel))
        Assert.True(session:SubmitLine("IF PEEK(&H82*32+2)<>&HFE THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE &H82*32+2,&H80",cancel))
        Assert.True(session:SubmitLine("OUT &H3C4,2:OUT &H3C5,3:OUT &H3C4,4:OUT &H3C5,3:OUT &H3CE,5:OUT &H3CF,&H10:OUT &H3CE,6:OUT &H3CF,&HE",cancel))
        Assert.True(session:SubmitLine(e"PRINT \"\u0393\";",cancel))
        VAR frame := terminal:CaptureSnapshot()
        Assert.Equal((BYTE)0x82,frame:Characters[0])
        Assert.Equal(0x80,frame:Font:RowMask(0x82,2))
        Assert.True(session:SubmitLine(e"SCREEN 9:KEY OFF:CLS:COLOR 15:PRINT \"\u0393\";",cancel))
        VAR graphic := Assert.IsType<BasicIndexedSnapshot>(terminal:CaptureDisplaySnapshot())
        Assert.Equal(0xFE,graphic:Mode:Font:RowMask(0x82,2))
        FOR VAR column := 0 UPTO 7
            Assert.Equal((BYTE)IIF(column < 7,15,0),graphic:Pixels[2*graphic:Mode:PixelWidth+column])
        NEXT
        Assert.Equal(0x82,terminal:ScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("SCREEN 0",cancel))
        Assert.Equal(0xFE,terminal:CaptureSnapshot():Font:RowMask(0x82,2))
    END METHOD

    [Fact];
    PUBLIC METHOD ByteFunctionsAndGuestStringsWorkInEveryCodePage() AS VOID
        VAR cancellation := CancellationToken.None
        FOREACH page AS BasicCodePage IN BasicCodePage.Available
            USING VAR output := StringWriter{}
            VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,page}
            USING VAR session := BasicSession{terminal}
            Assert.True(session:SubmitLine("10 FOR I%=0 TO 255",cancellation))
            Assert.True(session:SubmitLine("20 A$=CHR$(I%):IF ASC(A$)<>I% OR LEN(A$)<>1 THEN ERROR 5",cancellation))
            Assert.True(session:SubmitLine("30 IF ASC(MID$(A$+A$,2,1))<>I% THEN ERROR 5",cancellation))
            Assert.True(session:SubmitLine("40 NEXT I%",cancellation))
            Assert.True(session:SubmitLine("50 IF CVI(MKI$(-12345))<>-12345 OR CVS(MKS$(1.25))<>1.25 THEN ERROR 5",cancellation))
            Assert.True(session:SubmitLine("60 IF CHR$(128)>=CHR$(255) OR INSTR(CHR$(128)+CHR$(255),CHR$(255))<>2 THEN ERROR 5",cancellation))
            Assert.True(session:SubmitLine("RUN",cancellation),page:Name+" "+output:ToString())
        NEXT
    END METHOD

    [Fact];
    PUBLIC METHOD GreekProgramFilesPreserveLiteralBytesInEveryFormat() AS VOID
        VAR page := BasicCodePage.Get(737)
        VAR greek := e"\u0391\u03B1\u03AC\u03C2"
        VAR greekBytes := <BYTE>{0x80,0x98,0xE1,0xAA}
        VAR folder := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
        Directory.CreateDirectory(folder)
        TRY
            VAR program := BasicProgram{page}
            Assert.True(program:TryEdit(e"10 LPRINT \""+greek+e"\""))
            VAR asciiBytes := List<BYTE>{Encoding.ASCII:GetBytes(e"10 LPRINT \"")}
            asciiBytes:AddRange(greekBytes)
            asciiBytes:AddRange(<BYTE>{34,13,10,26})
            VAR expectedSpool := List<BYTE>{greekBytes}
            expectedSpool:AddRange(<BYTE>{13,10})
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                VAR filename := Path.Combine(folder,format:ToString()+".bas")
                BasicProgramCodec.Save(program,filename,format)
                IF format == BasicProgramFormat.Ascii
                    Assert.Equal(asciiBytes:ToArray(),File.ReadAllBytes(filename))
                ELSE
                    Assert.Equal(IIF(format == BasicProgramFormat.Tokenized,(BYTE)0xFF,(BYTE)0xFE),File.ReadAllBytes(filename)[0])
                ENDIF
                VAR loaded := BasicProgramCodec.Load(filename,page)
                Assert.Same(page,loaded:CodePage)
                IF format != BasicProgramFormat.@@Protected
                    Assert.Equal(program:GetLine(10):Source,loaded:GetLine(10):Source)
                ENDIF
                VAR printers := BasicPrinters{NULL,page}
                VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega,page}
                USING VAR session := BasicSession{terminal,printers}
                Assert.True(session:RunFile(filename,CancellationToken.None))
                Assert.Equal(expectedSpool:ToArray(),printers:GetPort(1):GetBytes())
            NEXT
        FINALLY
            Directory.Delete(folder,TRUE)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ConcurrentSessionsKeepTheirOwnCodePages() AS VOID
        VAR page := BasicCodePage.Get(737)
        USING VAR greekOutput := StringWriter{}
        USING VAR defaultOutput := StringWriter{}
        VAR greekTerminal := BasicTextTerminal{StringReader{e"\u0391\u03B1"},greekOutput,BasicVideoProfile.Ega,page}
        USING VAR greekSession := BasicSession{greekTerminal}
        USING VAR defaultSession := BasicSession{defaultOutput}
        VAR first := Task.Run<LOGIC>({ => greekSession:SubmitLine("PRINT CHR$(128);",CancellationToken.None) })
        VAR second := Task.Run<LOGIC>({ => defaultSession:SubmitLine("PRINT CHR$(128);",CancellationToken.None) })
        Task.WaitAll(<Task>{first,second})
        Assert.True(first:Result)
        Assert.True(second:Result)
        Assert.Equal(e"\u0391",greekOutput:ToString())
        Assert.Equal(e"\u00C7",defaultOutput:ToString())
        Assert.Equal(e"\u0391\u03B1",greekTerminal:ReadFixed(2,CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD GreekDosFilesAndDataUseSelectedPageAndCaseTable() AS VOID
        VAR page := BasicCodePage.Get(737)
        VAR greek := e"\u0391\u03B1\u03AC\u03C2"
        VAR greekBytes := <BYTE>{0x80,0x98,0xE1,0xAA}
        VAR root := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
        Directory.CreateDirectory(root)
        TRY
            VAR mapped := Dictionary<CHAR,STRING>{}
            mapped:Add('A',root)
            USING VAR output := StringWriter{}
            VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,page}
            VAR options := BasicSessionOptions{mounts := mapped,defaultDrive := 'A',codePage := page}
            USING VAR session := BasicSession{terminal,BasicPrinters{NULL,page},FALSE,options}
            VAR cancel := CancellationToken.None
            VAR fileName := e"\u03B1\u03AC.DAT"
            VAR uppercaseName := e"\u0391\u0386.DAT"
            Assert.True(session:SubmitLine(e"OPEN \""+fileName+e"\" FOR OUTPUT AS #1",cancel))
            Assert.True(session:SubmitLine("IF PEEK(VARPTR(#1)+2)<>128 OR PEEK(VARPTR(#1)+3)<>234 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"PRINT#1,\""+greek+e"\":CLOSE",cancel))
            VAR textBytes := List<BYTE>{greekBytes}
            textBytes:AddRange(<BYTE>{13,10,26})
            Assert.Equal(textBytes:ToArray(),File.ReadAllBytes(Path.Combine(root,uppercaseName)))
            Assert.True(session:SubmitLine(e"OPEN \""+fileName+e"\" FOR INPUT AS #1:LINE INPUT#1,A$:CLOSE",cancel))
            Assert.True(session:SubmitLine(e"IF A$<>\""+greek+e"\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"OPEN \"REC.DAT\" AS #1 LEN=4:FIELD #1,4 AS R$:LSET R$=A$:PUT #1,1:CLOSE",cancel))
            Assert.Equal(greekBytes,File.ReadAllBytes(Path.Combine(root,"REC.DAT")))
            Assert.True(session:SubmitLine(e"ENVIRON \"TEST="+greek+e"\"",cancel))
            Assert.True(session:SubmitLine(e"IF ENVIRON$(\"TEST\")<>A$ THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"FILES \""+e"\u03B1*.DAT\"",cancel))
            Assert.Contains(e"\u0391\u0386",output:ToString())
            Assert.True(session:SubmitLine(e"NAME \""+fileName+e"\" AS \"\u03B2.DAT\"",cancel))
            Assert.True(File.Exists(Path.Combine(root,e"\u0392.DAT")))
            Assert.True(session:SubmitLine(e"KILL \"\u03B2.DAT\"",cancel))
            Assert.False(File.Exists(Path.Combine(root,e"\u0392.DAT")))
        FINALLY
            Directory.Delete(root,TRUE)
        END TRY
    END METHOD
END CLASS
