USING System
USING System.Collections.Generic
USING System.Drawing
USING System.Globalization
USING System.IO
USING System.Runtime.ExceptionServices
USING System.Threading
USING System.Reflection
USING System.Text
USING System.Text.Json
USING System.Windows.Forms
USING Xunit
USING XsBasic.Core
USING XsBasic.Desktop
NAMESPACE XsBasic.Desktop.Tests

FUNCTION Start() AS VOID
END FUNCTION

// Let device deadlines advance deterministically while a BASIC program is
// running. Process smoke checks also execute the fixture with real time.
INTERNAL SEALED CLASS DeviceFixtureClock INHERIT TimeProvider
    PRIVATE _utc := DateTimeOffset{2024,2,28,12,34,56,TimeSpan.Zero} AS DateTimeOffset
    PRIVATE _timestamp AS INT64

    PUBLIC OVERRIDE PROPERTY TimestampFrequency AS INT64 => TimeSpan.TicksPerSecond
    PUBLIC OVERRIDE PROPERTY LocalTimeZone AS TimeZoneInfo => TimeZoneInfo.Utc

    PUBLIC OVERRIDE METHOD GetUtcNow() AS DateTimeOffset
        RETURN _utc.AddTicks(_timestamp)
    END METHOD

    PUBLIC OVERRIDE METHOD GetTimestamp() AS INT64
        _timestamp += 20*TimeSpan.TicksPerMillisecond
        RETURN _timestamp
    END METHOD
END CLASS

PUBLIC CLASS PresentationTests
    [Fact];
    PUBLIC METHOD NativeCodePageCatalogAndGreekKeyboardUseTheSelectedMapping() AS VOID
        RunOnSta({ =>
            USING VAR catalog := BasicCodePageCatalogForm{}
            Assert.Equal(BasicCodePage.CatalogText(),catalog:CatalogText)
            VAR page := BasicCodePage.Get(737)
            USING VAR form := BasicDesktopForm{NULL,BasicPrinters{NULL,page},BasicVideoProfile.Ega}
            Assert.Equal(BasicProductInfo.DisplayName,form:Text)
            VAR handle := form:Handle
            VAR keypressHandler := typeof(BasicDesktopForm):GetMethod("OnKeyPress",BindingFlags.Instance | BindingFlags.NonPublic)
            Assert.NotNull(keypressHandler)
            keypressHandler:Invoke(form,<OBJECT>{KeyPressEventArgs{(CHAR)0x03AC}})
            FOREACH digit AS INT IN <INT>{1,2,8}
                VAR scan := BasicKeyMap.PhysicalScanCode(0x60+digit)
                VAR details := 0x20000001 | ((INT)scan << 16)
                VAR down := Message.Create(handle,0x104,IntPtr{0x60+digit},IntPtr{details})
                Assert.True(form:PreFilterMessage(REF down))
                VAR released := Message.Create(handle,0x105,IntPtr{0x60+digit},IntPtr{(INT64)((DWORD)details | 0xC0000000U)})
                Assert.True(form:PreFilterMessage(REF released))
            NEXT
            VAR altRelease := Message.Create(handle,0x105,IntPtr{0x12},IntPtr{(INT64)0xE0380001U})
            Assert.True(form:PreFilterMessage(REF altRelease))
            VAR field := typeof(BasicDesktopForm):GetField("_keyboard",BindingFlags.Instance | BindingFlags.NonPublic)
            Assert.NotNull(field)
            VAR keyboard := Assert.IsType<BasicKeyboardQueue>(field:GetValue(form))
            VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{},BasicVideoProfile.Ega,page}
            Assert.Equal(e"\u03AC",terminal:Inkey(CancellationToken.None))
            Assert.Equal(e"\u0391",terminal:Inkey(CancellationToken.None))
        })
    END METHOD

    [Theory];
    [InlineData("cga",0,0,0xFC)];
    [InlineData("cga",1,0,0xFC)];
    [InlineData("ega",0,2,0xFE)];
    [InlineData("ega",7,0,0xFC)];
    [InlineData("ega",9,2,0xFE)];
    [InlineData("mda",0,2,0xFE)];
    [InlineData("ega-mono",0,2,0x1FC)];
    [InlineData("ega-mono",10,2,0xFE)];
    PUBLIC METHOD GreekGlyphsReachTheNativeBitmap(profileName AS STRING, screenMode AS INT, row AS INT, mask AS INT) AS VOID
        RunOnSta({ =>
            VAR profile := BasicVideoProfile.Parse(profileName)
            USING VAR display := BasicDisplayControl{}
            VAR cancel := CancellationToken.None
            FOREACH number AS INT IN <INT>{737,851,869,1253}
                VAR page := BasicCodePage.Get(number)
                VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile,page}
                USING VAR session := BasicSession{terminal}
                Assert.True(session:SubmitLine("SCREEN "+screenMode:ToString(CultureInfo.InvariantCulture)+e":KEY OFF:PRINT \"\u0393\";",cancel))
                VAR frame := terminal:CaptureDisplaySnapshot()
                VAR code := page:Encode(e"\u0393")[0]
                VAR expectedMask := IIF(profile:Adapter == BasicVideoAdapter.Mda .AND. code >= 0xC0 .AND. code <= 0xDF,mask | ((mask >> 1) & 1),mask)
                Assert.Equal(expectedMask,frame:Mode:Font:RowMask(code,row))
                VAR text := frame ASTYPE BasicTextSnapshot
                LOCAL foreground AS INT
                LOCAL background AS INT
                IF text != NULL
                    Assert.Equal(code,text:Characters[0])
                    foreground := text:ForegroundColor(text:Attributes[0])
                    background := text:BackgroundColor(text:Attributes[0])
                ELSE
                    VAR graphic := Assert.IsType<BasicIndexedSnapshot>(frame)
                    foreground := graphic:Palette[graphic:Pixels[row*frame:Mode:PixelWidth]]
                    background := graphic:Palette[0]
                ENDIF
                Assert.NotEqual(background,foreground)
                display:Size := Size{1440,1080}
                display:PresentFrame(frame,TRUE,FALSE)
                USING VAR raster := DrawDisplay(display)
                AssertRenderedGlyph(raster,frame:Mode,row,expectedMask,foreground,background)
                display:Size := Size{1080,810}
                USING VAR resized := DrawDisplay(display)
                AssertRenderedGlyph(resized,frame:Mode,row,expectedMask,foreground,background)
            NEXT
        })
    END METHOD

    PRIVATE STATIC METHOD AssertRenderedGlyph(raster AS Bitmap, mode AS BasicDisplayMode, row AS INT, mask AS INT, foreground AS INT, background AS INT) AS VOID
        VAR borderSize := Math.Max(1,Math.Min(raster:Width,raster:Height)/50)
        VAR scale := Math.Min((REAL8)(raster:Width-2*borderSize)/mode:AspectWidth,(REAL8)(raster:Height-2*borderSize)/mode:AspectHeight)
        VAR viewportWidth := (INT)Math.Floor(scale*mode:AspectWidth)
        VAR viewportHeight := (INT)Math.Floor(scale*mode:AspectHeight)
        VAR top := (raster:Height-viewportHeight)/2
        VAR left := (raster:Width-viewportWidth)/2
        VAR y := top+(INT)Math.Floor((row+0.5)*viewportHeight/mode:PixelHeight)
        FOR VAR column := 0 UPTO mode:CellWidth-1
            VAR x := left+(INT)Math.Floor((column+0.5)*viewportWidth/mode:PixelWidth)
            VAR expected := IIF((mask & (1 << (mode:CellWidth-1-column))) != 0,foreground,background)
            Assert.Equal(expected,raster:GetPixel(x,y):ToArgb())
        NEXT
    END METHOD

    [Theory];
    [InlineData(737,130,225,170,225,153,234,129)];
    [InlineData(851,166,155,237,155,215,134,165)];
    [InlineData(869,166,155,237,155,215,134,165)];
    [InlineData(1253,195,220,242,220,226,162,194)];
    [InlineData(28597,195,220,242,220,226,182,194)];
    [InlineData(10006,161,192,247,192,226,205,181)];
    PUBLIC METHOD InternationalFixtureRendersGreekProgramsInEveryFormat(number AS INT, first AS INT, second AS INT, third AS INT, lowerFirst AS INT, lowerSecond AS INT, upperFirst AS INT, upperSecond AS INT) AS VOID
        RunOnSta({ =>
            VAR page := BasicCodePage.Get(number)
            VAR bytes := <BYTE>{(BYTE)first,(BYTE)second,(BYTE)third}
            VAR nameBytes := <BYTE>{(BYTE)lowerFirst,(BYTE)lowerSecond}
            VAR upperBytes := <BYTE>{(BYTE)upperFirst,(BYTE)upperSecond}
            VAR template := File.ReadAllText(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase16CodePages.bas"),Encoding.ASCII)
            VAR body := template:Substring(template:IndexOf((CHAR)10)+1):Replace(e"\r\n",e"\n"):Replace(e"\n",e"\r\n")
            VAR rawSource := List<BYTE>{Encoding.ASCII:GetBytes(e"10 DATA \"")}
            rawSource:AddRange(bytes)
            rawSource:AddRange(Encoding.ASCII:GetBytes(e"\","+String.Join<BYTE>(",",bytes)+e",\""))
            rawSource:AddRange(nameBytes)
            rawSource:AddRange(Encoding.ASCII:GetBytes(e"\","+String.Join<BYTE>(",",upperBytes)+e"\r\n"+body))
            VAR expectedSpool := List<BYTE>{bytes}
            expectedSpool:AddRange(Encoding.ASCII:GetBytes(e"\r\nPHASE16 OK\r\n"))
            VAR expectedFile := List<BYTE>{bytes}
            expectedFile:AddRange(<BYTE>{13,10,26})
            VAR expectedRecord := List<BYTE>{bytes}
            expectedRecord:AddRange(<BYTE>{0,255})
            VAR root := Directory.CreateTempSubdirectory("xsbasic-phase16-"):FullName
            USING VAR display := BasicDisplayControl{}
            TRY
                VAR sourceFile := Path.Combine(root,"SOURCE.BAS")
                File.WriteAllBytes(sourceFile,rawSource:ToArray())
                VAR program := BasicProgramCodec.Load(sourceFile,page)
                FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Cga,BasicVideoProfile.Ega}
                    FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                        VAR folder := Path.Combine(root,profile:Name+"-"+format:ToString())
                        Directory.CreateDirectory(folder)
                        VAR filename := Path.Combine(folder,"MAIN.BAS")
                        IF format == BasicProgramFormat.Ascii
                            File.WriteAllBytes(filename,rawSource:ToArray())
                        ELSE
                            BasicProgramCodec.Save(program,filename,format)
                        ENDIF
                        VAR drives := Dictionary<CHAR,STRING>{}
                        drives:Add('A',folder)
                        VAR options := BasicSessionOptions{mounts := drives,defaultDrive := 'A',codePage := page}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile,page}
                        VAR printers := BasicPrinters{NULL,page}
                        USING VAR session := BasicSession{terminal,printers,FALSE,options}
                        Assert.True(session:RunFile(filename,CancellationToken.None))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(expectedSpool:ToArray(),printers:GetPort(1):GetBytes())
                        Assert.Equal(expectedFile:ToArray(),File.ReadAllBytes(Path.Combine(folder,e"\u0386\u0392.DAT")))
                        Assert.Equal(expectedRecord:ToArray(),File.ReadAllBytes(Path.Combine(folder,"CPREC.DAT")))
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal(0xFC,frame:Mode:Font:RowMask((BYTE)first,0))
                        Assert.NotEqual((BYTE)0,frame:Pixels[0])
                        display:Size := Size{1440,1080}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        AssertRenderedGlyph(raster,frame:Mode,0,0xFC,frame:Palette[frame:Pixels[0]],frame:Palette[0])
                    NEXT
                NEXT
            FINALLY
                Directory.Delete(root,TRUE)
            END TRY
        })
    END METHOD

    [Fact];
    PUBLIC METHOD NativeAltKeypadMessagesAreConsumedBeforeUnicodeTranslation() AS VOID
        RunOnSta({ =>
            USING VAR form := BasicDesktopForm{NULL}
            VAR handle := form:Handle
            // Dedicated enhanced Home is not a keypad digit.
            VAR navigation := Message.Create(handle,0x104,IntPtr{0x24},IntPtr{0x21470001})
            Assert.False(form:PreFilterMessage(REF navigation))
            FOREACH digit AS INT IN <INT>{1,3,0}
                VAR scan := BasicKeyMap.PhysicalScanCode(0x60+digit)
                VAR details := 0x20000001 | ((INT)scan << 16)
                VAR down := Message.Create(handle,0x104,IntPtr{0x60+digit},IntPtr{details})
                Assert.True(form:PreFilterMessage(REF down))
                VAR released := Message.Create(handle,0x105,IntPtr{0x60+digit},IntPtr{(INT64)((DWORD)details | 0xC0000000U)})
                Assert.True(form:PreFilterMessage(REF released))
            NEXT
            VAR altRelease := Message.Create(handle,0x105,IntPtr{0x12},IntPtr{(INT64)0xE0380001U})
            Assert.True(form:PreFilterMessage(REF altRelease))
            VAR field := typeof(BasicDesktopForm):GetField("_keyboard",BindingFlags.Instance | BindingFlags.NonPublic)
            Assert.NotNull(field)
            VAR keyboard := Assert.IsType<BasicKeyboardQueue>(field:GetValue(form))
            VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}
            Assert.Equal(BasicText.Decode(<BYTE>{130}),terminal:Inkey(CancellationToken.None))
            Assert.Equal("",terminal:Inkey(CancellationToken.None))
        })
    END METHOD

    [Fact];
    PUBLIC METHOD DosEventAndDrawWordCorrectionsRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase13Corrections.bas"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase13-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile}
                        VAR driveMap := Dictionary<CHAR,STRING>{}
                        driveMap:Add('A',folder)
                        VAR fixtureDevices := BasicPeripheralOptions{DeviceFixtureClock{}}
                        VAR options := BasicSessionOptions{3,128,driveMap,'A',NULL,fixtureDevices}
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE13 OK\r\n"),spool:ToArray())
                        VAR dataFolder := Path.Combine(folder,"P13WORK")
                        VAR renamedName := BasicText.Decode(<BYTE>{153})+".DAT"
                        VAR extendedName := BasicText.Decode(<BYTE>{255})+"X.DAT"
                        Assert.Equal(<BYTE>{69,26},File.ReadAllBytes(Path.Combine(dataFolder,renamedName)))
                        Assert.Equal(<BYTE>{70,70,26},File.ReadAllBytes(Path.Combine(dataFolder,extendedName)))
                        Assert.Equal(<BYTE>{65,26},File.ReadAllBytes(Path.Combine(dataFolder,"A1.TMP")))
                        Assert.Equal(<BYTE>{90,26},File.ReadAllBytes(Path.Combine(dataFolder,"Z1.TMP")))
                        Assert.Equal(4,Directory.GetFileSystemEntries(dataFolder):Length)

                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal((BYTE)2,frame:Pixels[80*320+90])
                        Assert.Equal((BYTE)2,frame:Pixels[90*320+90])
                        Assert.Equal((BYTE)1,frame:Pixels[110*320+130])
                        Assert.Equal((BYTE)1,frame:Pixels[120*320+130])
                        Assert.Equal((BYTE)0,frame:Pixels[150*320+200])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[2],raster:GetPixel(191,227):ToArgb())
                        Assert.Equal(frame:Palette[1],raster:GetPixel(271,299):ToArgb())
                        Assert.Equal(frame:Palette[0],raster:GetPixel(411,371):ToArgb())
                        display:Size := Size{400,240}
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[2],resizedRaster:GetPixel(132,109):ToArgb())
                        Assert.Equal(frame:Palette[1],resizedRaster:GetPixel(171,144):ToArgb())
                        Assert.Equal(frame:Palette[0],resizedRaster:GetPixel(238,178):ToArgb())
                    FINALLY
                        Directory.Delete(folder,TRUE)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD EvaluationOrderAndStringCorrectionsRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase14Corrections.bas"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase14-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile}
                        VAR driveMap := Dictionary<CHAR,STRING>{}
                        driveMap:Add('A',folder)
                        VAR options := BasicSessionOptions{3,128,driveMap,'A',NULL,BasicPeripheralOptions{DeviceFixtureClock{}}}
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE14 OK\r\n"),spool:ToArray())
                        Assert.Equal(BasicText.Encode(e"11,22\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(Path.Combine(folder,"NUM14.DAT")))
                        Assert.Equal(BasicText.Encode(e"FIRST\r\nSECOND\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(Path.Combine(folder,"LINE14.DAT")))
                        VAR recordBytes := <BYTE>{65,66,65,66,65,66,71,72,32,32,32,32,32,32,71,72,130,255,130,255,130,255,71,72}
                        Assert.Equal(recordBytes,File.ReadAllBytes(Path.Combine(folder,"REC14.DAT")))

                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal((BYTE)2,frame:Pixels[80*320+90])
                        Assert.Equal((BYTE)2,frame:Pixels[80*320+154])
                        Assert.Equal((BYTE)1,frame:Pixels[110*320+130])
                        Assert.Equal((BYTE)1,frame:Pixels[120*320+130])
                        Assert.Equal((BYTE)0,frame:Pixels[150*320+200])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[2],raster:GetPixel(191,203):ToArgb())
                        Assert.Equal(frame:Palette[1],raster:GetPixel(271,299):ToArgb())
                        Assert.Equal(frame:Palette[0],raster:GetPixel(411,371):ToArgb())
                        display:Size := Size{400,240}
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[2],resizedRaster:GetPixel(132,97):ToArgb())
                        Assert.Equal(frame:Palette[1],resizedRaster:GetPixel(171,144):ToArgb())
                        Assert.Equal(frame:Palette[0],resizedRaster:GetPixel(238,178):ToArgb())
                    FINALLY
                        FOREACH fixtureName AS STRING IN <STRING>{"MAIN.BAS","NUM14.DAT","LINE14.DAT","REC14.DAT"}
                            File.Delete(Path.Combine(folder,fixtureName))
                        NEXT
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD MachineCodeAndBiosDrawingRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase18Machine.bas"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase18-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile}
                        VAR driveMap := Dictionary<CHAR,STRING>{}
                        driveMap:Add('A',folder)
                        VAR options := BasicSessionOptions{mounts := driveMap,defaultDrive := 'A'}
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE18 OK\r\n"),spool:ToArray())
                        Assert.Equal(<BYTE>{0,26,255,13,10},File.ReadAllBytes(Path.Combine(folder,"MACH.DAT")))
                        Assert.Equal(<BYTE>{0xFD,0,0x50,0x40,1,4,0,0x83,0x07,0x05,0xCB,26},File.ReadAllBytes(Path.Combine(folder,"CODE.BIN")))
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal((BYTE)2,frame:Pixels[0])
                        Assert.Equal((BYTE)2,frame:Pixels[31])
                        Assert.Equal((BYTE)0,frame:Pixels[32])
                        Assert.Equal((BYTE)3,frame:Pixels[3*320+40])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[2],raster:GetPixel(11,11):ToArgb())
                        Assert.Equal(frame:Palette[2],raster:GetPixel(73,11):ToArgb())
                        Assert.Equal(frame:Palette[0],raster:GetPixel(75,11):ToArgb())
                        Assert.Equal(frame:Palette[3],raster:GetPixel(91,18):ToArgb())
                    FINALLY
                        FOREACH fixtureName AS STRING IN <STRING>{"MAIN.BAS","CODE.BIN","MACH.DAT"}
                            File.Delete(Path.Combine(folder,fixtureName))
                        NEXT
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD EvaluationRecoveryAndCompletedTransfersRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase15Corrections.bas"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase15-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        USING VAR spool := MemoryStream{}
                        USING VAR output := StringWriter{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,output,publisher,profile}
                        VAR driveMap := Dictionary<CHAR,STRING>{}
                        driveMap:Add('A',folder)
                        VAR options := BasicSessionOptions{3,128,driveMap,'A',NULL,BasicPeripheralOptions{DeviceFixtureClock{}}}
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE15 OK\r\n"),spool:ToArray())
                        Assert.Contains("F1 NEW"+Environment.NewLine,output:ToString())
                        Assert.Equal(BasicText.Encode(e"-&H10,+&O10,&H10,-16\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(Path.Combine(folder,"NUM15.DAT")))
                        Assert.Equal(BasicText.Encode("ABCD"),File.ReadAllBytes(Path.Combine(folder,"REC15.DAT")))
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal((BYTE)3,frame:Pixels[80*320+90])
                        Assert.Equal((BYTE)3,frame:Pixels[120*320+130])
                        Assert.Equal((BYTE)0,frame:Pixels[150*320+200])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],raster:GetPixel(191,203):ToArgb())
                        Assert.Equal(frame:Palette[3],raster:GetPixel(271,299):ToArgb())
                        Assert.Equal(frame:Palette[0],raster:GetPixel(411,371):ToArgb())
                        // This viewport is 320 pixels wide, so both isolated
                        // sprite pixels survive the aspect-correct resize.
                        display:Size := Size{400,248}
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],resizedRaster:GetPixel(130,100):ToArgb())
                        Assert.Equal(frame:Palette[3],resizedRaster:GetPixel(170,148):ToArgb())
                        Assert.Equal(frame:Palette[0],resizedRaster:GetPixel(240,184):ToArgb())
                    FINALLY
                        FOREACH fixtureName AS STRING IN <STRING>{"MAIN.BAS","NUM15.DAT","REC15.DAT"}
                            File.Delete(Path.Combine(folder,fixtureName))
                        NEXT
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD ConditionalLoopsAndMacroCorrectionsRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase12Corrections.bas"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase12-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile}
                        VAR options := BasicHostOptions{<STRING>{"--sound","off"}}:SessionOptions
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE12 OK\r\n"),spool:ToArray())
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal((BYTE)3,frame:Pixels[101*320+104])
                        Assert.Equal((BYTE)3,frame:Pixels[103*320+106])
                        Assert.Equal((BYTE)3,frame:Pixels[110*320+116])
                        Assert.Equal((BYTE)0,frame:Pixels[150*320+200])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],raster:GetPixel(240,275):ToArgb())
                        display:Size := Size{400,240}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],resizedRaster:GetPixel(156,133):ToArgb())
                    FINALLY
                        File.Delete(filename)
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD ContinuedProgramsAndSerialRecoveryRenderInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR fixtureFolder := Path.Combine(AppContext.BaseDirectory,"Fixtures")
            VAR program := BasicProgramCodec.Load(Path.Combine(fixtureFolder,"Phase11Corrections.bas"))
            VAR continuation := Convert.FromHexString(String.Concat(File.ReadAllLines(Path.Combine(fixtureFolder,"Phase11Continuation.hex"))))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase11-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    VAR following := Path.Combine(folder,"NEXT11.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        File.WriteAllBytes(following,continuation)
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,profile}
                        VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A","--com1","loopback","/C:4","--sound","off"}}:SessionOptions
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(BasicText.Encode(e"PHASE11 OK\r\n"),spool:ToArray())
                        Assert.Equal(continuation,File.ReadAllBytes(following))
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal(320,frame:Mode:PixelWidth)
                        Assert.Equal(200,frame:Mode:PixelHeight)
                        Assert.Equal((BYTE)3,frame:Pixels[80*320+80])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],raster:GetPixel(180,220):ToArgb())
                        display:Size := Size{400,240}
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(frame:Palette[3],resizedRaster:GetPixel(130,100):ToArgb())
                    FINALLY
                        File.Delete(filename)
                        File.Delete(following)
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD PreservedPhysicalPagesReachTheNativeRendererInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase9Corrections.bas"))
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase9-"):FullName
                VAR filename := Path.Combine(folder,"MAIN.BAS")
                VAR dataFilename := Path.Combine(folder,"REC9.DAT")
                TRY
                    BasicProgramCodec.Save(program,filename,format)
                    USING VAR spool := MemoryStream{}
                    VAR publisher := BasicDisplayPublisher{}
                    VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
                    VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A","--com1","loopback","/C:16","/S:256","--sound","off"}}:SessionOptions
                    USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                    USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                    Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                    Assert.True(session:ExitRequested)
                    Assert.Equal(BasicText.Encode(e"PHASE9 OK\r\n"),spool:ToArray())
                    VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                    Assert.Equal(0,frame:ActivePage)
                    Assert.Equal(2,frame:VisiblePage)
                    Assert.Equal((BYTE)5,frame:Pixels[50*640+100])
                    Assert.False(frame:CursorVisible)
                    display:PresentFrame(frame,TRUE,FALSE)
                    USING VAR raster := DrawDisplay(display)
                    Assert.Equal(BasicVideoPalette.Ega[5],raster:GetPixel(110,130):ToArgb())
                FINALLY
                    File.Delete(filename)
                    File.Delete(dataFilename)
                    Directory.Delete(folder)
                END TRY
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD DeviceTransferAndBiosShadowFixtureRendersInEveryFormat() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgramCodec.Load(Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase10Corrections.bas"))
            VAR image := <BYTE>{0xFD,0,0x80,100,0,6,0,65,26,66,13,10,255}
            VAR inputBytes := List<BYTE>{image}
            inputBytes:AddRange(<BYTE>{99,100})
            VAR expectedDisk := List<BYTE>{image}
            expectedDisk:Add(26)
            VAR expectedSpool := List<BYTE>{image}
            expectedSpool:AddRange(BasicText.Encode(e"PHASE10 OK\r\n"))
            USING VAR display := BasicDisplayControl{}
            FOREACH profile AS BasicVideoProfile IN <BasicVideoProfile>{BasicVideoProfile.Ega,BasicVideoProfile.Cga}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase10-"):FullName
                    VAR filename := Path.Combine(folder,"MAIN.BAS")
                    VAR inputFilename := Path.Combine(folder,"TAIL10.BAS")
                    VAR copyFilename := Path.Combine(folder,"COPY10.BAS")
                    TRY
                        BasicProgramCodec.Save(program,filename,format)
                        File.WriteAllBytes(inputFilename,inputBytes:ToArray())
                        USING VAR spool := MemoryStream{}
                        USING VAR keyboard := BasicKeyboardQueue{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{keyboard,TextWriter.Null,publisher,profile}
                        VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A","--sound","off"}}:SessionOptions
                        USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(5)}
                        Assert.True(session:RunFile(filename,cancellation:Token),BasicText.Decode(spool:ToArray()))
                        Assert.True(session:ExitRequested)
                        Assert.Equal(expectedSpool:ToArray(),spool:ToArray())
                        Assert.Equal(expectedDisk:ToArray(),File.ReadAllBytes(copyFilename))
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        Assert.Equal(1,frame:Mode:ScreenMode)
                        Assert.Equal(320,frame:Mode:PixelWidth)
                        Assert.Equal(200,frame:Mode:PixelHeight)
                        Assert.Equal((BYTE)3,frame:Pixels[80*320+80])
                        display:Size := Size{660,500}
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(BasicVideoPalette.Ega[15],raster:GetPixel(180,220):ToArgb())
                        display:Size := Size{400,240}
                        USING VAR resizedRaster := DrawDisplay(display)
                        Assert.Equal(BasicVideoPalette.Ega[15],resizedRaster:GetPixel(130,100):ToArgb())
                    FINALLY
                        File.Delete(filename)
                        File.Delete(inputFilename)
                        File.Delete(copyFilename)
                        Directory.Delete(folder)
                    END TRY
                NEXT
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD InventoryPresentationReferencesAreExecutableTests() AS VOID
        USING VAR inventory := JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory,"CompatibilityForms.json")))
        VAR names := HashSet<STRING>{StringComparer.Ordinal}
        FOREACH testClass AS Type IN typeof(PresentationTests):Assembly:GetTypes()
            FOREACH testMethod AS MethodInfo IN testClass:GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static)
                IF testMethod:IsDefined(typeof(FactAttribute),TRUE)
                    names:Add(testClass:FullName+"."+testMethod:Name)
                ENDIF
            NEXT
        NEXT
        FOREACH entry AS JsonElement IN inventory:RootElement:GetProperty("entries"):EnumerateArray()
            FOREACH form AS JsonElement IN entry:GetProperty("forms"):EnumerateArray()
                FOREACH test AS JsonElement IN form:GetProperty("tests"):EnumerateArray()
                    VAR name := test:GetString()
                    IF name:StartsWith("XsBasic.Desktop.Tests.",StringComparison.Ordinal)
                        Assert.True(names:Contains(name),name)
                    ENDIF
                NEXT
            NEXT
        NEXT
    END METHOD

    [Fact];
    PUBLIC METHOD IndexedFrameFitsAspectAndPreservesPaletteOnResize() AS VOID
        RunOnSta({ =>
            USING VAR display := BasicDisplayControl{}
            VAR mode := BasicDisplayMode{1,2,2,0,0,1}
            VAR palette := <INT>{Color.Black.ToArgb(),Color.Red.ToArgb(),Color.Lime.ToArgb(),Color.Blue.ToArgb(),Color.Yellow.ToArgb(),Color.Magenta.ToArgb()}
            VAR frame := BasicIndexedSnapshot{1,mode,0,0,<BYTE>{1,2,3,4},palette,5}
            display:Size := Size{400,240}
            display:PresentFrame(frame,TRUE,TRUE)
            USING VAR wide := DrawDisplay(display)
            AssertPixel(Color.Black,wide,0,120)
            AssertPixel(Color.Magenta,wide,200,1)
            AssertPixel(Color.Red,wide,100,60)
            AssertPixel(Color.Lime,wide,300,60)
            AssertPixel(Color.Blue,wide,100,180)
            AssertPixel(Color.Yellow,wide,300,180)
            AssertPixel(Color.Magenta,wide,200,239)
            FOR VAR x := 50 UPTO 349
                VAR pixelColor := wide:GetPixel(x,60):ToArgb()
                Assert.True(pixelColor == palette[1] .OR. pixelColor == palette[2])
            NEXT
            // An unchanged frame is resized by painting the cached native raster.
            display:Size := Size{240,400}
            display:PresentFrame(frame,FALSE,FALSE)
            USING VAR tall := DrawDisplay(display)
            AssertPixel(Color.Black,tall,120,0)
            AssertPixel(Color.Magenta,tall,1,200)
            AssertPixel(Color.Red,tall,60,150)
            AssertPixel(Color.Lime,tall,180,150)
            AssertPixel(Color.Blue,tall,60,250)
            AssertPixel(Color.Yellow,tall,180,250)
            // A palette update and a different raster size both repaint correctly.
            palette[1] := Color.Cyan.ToArgb()
            display:PresentFrame(BasicIndexedSnapshot{2,mode,0,0,<BYTE>{1,2,3,4},palette,5},TRUE,TRUE)
            USING VAR recolored := DrawDisplay(display)
            AssertPixel(Color.Cyan,recolored,60,150)
            VAR resized := BasicDisplayMode{2,1,1,0,0,1}
            display:PresentFrame(BasicIndexedSnapshot{3,resized,0,0,<BYTE>{3},palette,5},TRUE,TRUE)
            USING VAR differentGeometry := DrawDisplay(display)
            AssertPixel(Color.Blue,differentGeometry,60,150)
            AssertPixel(Color.Blue,differentGeometry,180,250)
        })
    END METHOD

    [Fact];
    PUBLIC METHOD TextAndCursorBlinkRepaintTheSameSnapshot() AS VOID
        RunOnSta({ =>
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
            VAR session := BasicSession{terminal}
            Assert.True(session:SubmitLine("WIDTH 40:COLOR 31,1,2:PRINT CHR$(219);:LOCATE 1,1,1,12,13",CancellationToken.None))
            VAR frame := terminal:CaptureSnapshot()
            USING VAR display := BasicDisplayControl{}
            // A 640x480 viewport with a ten-pixel border gives predictable sample positions.
            display:Size := Size{660,500}
            display:PresentFrame(frame,TRUE,FALSE)
            USING VAR visibleText := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[15],visibleText:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[2],visibleText:GetPixel(330,3):ToArgb())
            display:PresentFrame(frame,FALSE,FALSE)
            USING VAR hiddenText := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[1],hiddenText:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[1],hiddenText:GetPixel(18,28):ToArgb())
            display:PresentFrame(frame,FALSE,TRUE)
            USING VAR cursor := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[1],cursor:GetPixel(18,19):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[15],cursor:GetPixel(18,28):ToArgb())
        })
    END METHOD

    [Fact];
    PUBLIC METHOD LiveBasicGraphicsPagesAndPaletteReachTheNativeControl() AS VOID
        RunOnSta({ =>
            VAR publisher := BasicDisplayPublisher{}
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
            VAR session := BasicSession{terminal}
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:LINE (0,0)-(159,199),4,BF:LINE (160,0)-(319,199),2,BF",CancellationToken.None))
            VAR first := (BasicIndexedSnapshot)publisher:Latest
            display:PresentFrame(first,TRUE,FALSE)
            USING VAR original := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[4],original:GetPixel(100,100):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[2],original:GetPixel(500,100):ToArgb())
            Assert.True(session:SubmitLine("PALETTE 4,1:SCREEN ,,1,0:LINE (0,0)-(319,199),14,BF",CancellationToken.None))
            display:PresentFrame(publisher:Latest,TRUE,FALSE)
            USING VAR hiddenPageFrame := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[1],hiddenPageFrame:GetPixel(100,100):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[2],hiddenPageFrame:GetPixel(500,100):ToArgb())
            Assert.True(session:SubmitLine("SCREEN ,,1,1",CancellationToken.None))
            display:Size := Size{400,240}
            display:PresentFrame(publisher:Latest,TRUE,FALSE)
            USING VAR switched := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[14],switched:GetPixel(200,120):ToArgb())
            Assert.True(session:SubmitLine("SCREEN 9:LINE (0,0)-(639,349),5,BF",CancellationToken.None))
            display:PresentFrame(publisher:Latest,TRUE,FALSE)
            USING VAR changedMode := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.Ega[5],changedMode:GetPixel(200,120):ToArgb())
            Assert.Equal(BasicVideoPalette.Ega[4],first:Palette[4])
        })
    END METHOD

    [Fact];
    PUBLIC METHOD MonochromeGraphicsBlinkRepaintsTheSameIndexedSnapshot() AS VOID
        RunOnSta({ =>
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.EgaMono}
            VAR session := BasicSession{terminal}
            Assert.True(session:SubmitLine("SCREEN 10:KEY OFF:LINE (0,0)-(639,349),2,BF:PALETTE 2,2",CancellationToken.None))
            VAR frame := terminal:CaptureDisplaySnapshot()
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            display:PresentFrame(frame,TRUE,FALSE)
            USING VAR offPhase := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.MonoLevel(0),offPhase:GetPixel(330,250):ToArgb())
            display:PresentFrame(frame,FALSE,FALSE)
            USING VAR onPhase := DrawDisplay(display)
            Assert.Equal(BasicVideoPalette.MonoLevel(2),onPhase:GetPixel(330,250):ToArgb())
        })
    END METHOD

    [Fact];
    PUBLIC METHOD AllProgramFormatsProduceTheSameNativeGraphicsFrame() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgram{}
            program:TryEdit("10 SCREEN 7:KEY OFF:LINE (0,0)-(159,199),4,BF")
            program:TryEdit("20 LINE (160,0)-(319,199),2,BF:END")
            VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
            TRY
                USING VAR display := BasicDisplayControl{}
                display:Size := Size{660,500}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    BasicProgramCodec.Save(program,filename,format)
                    VAR publisher := BasicDisplayPublisher{}
                    VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
                    VAR session := BasicSession{terminal}
                    Assert.True(session:RunFile(filename,CancellationToken.None))
                    VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                    Assert.Equal((BYTE)4,frame:Pixels[100*320+80])
                    Assert.Equal((BYTE)2,frame:Pixels[100*320+240])
                    display:PresentFrame(frame,TRUE,FALSE)
                    USING VAR raster := DrawDisplay(display)
                    Assert.Equal(BasicVideoPalette.Ega[4],raster:GetPixel(100,100):ToArgb())
                    Assert.Equal(BasicVideoPalette.Ega[2],raster:GetPixel(500,100):ToArgb())
                NEXT
            FINALLY
                File.Delete(filename)
            END TRY
        })
    END METHOD

    [Fact];
    PUBLIC METHOD SpriteAndRawPlaneChangesReachTheNativeControlInAllFormats() AS VOID
        RunOnSta({ =>
            VAR program := BasicProgram{}
            program:TryEdit("10 SCREEN 7:KEY OFF:DIM A%(40):LINE (0,0)-(15,7),4,BF:GET(0,0)-(15,7),A%")
            program:TryEdit("20 SCREEN 7,,1,1:PUT(40,40),A%,PSET:DEF SEG=&HA000:OUT &H3C4,2:OUT &H3C5,1:FOR Y%=0 TO 7:POKE 9797+Y%*40,&HFF:NEXT Y%")
            program:TryEdit("30 Q%=INP(&H3DA):OUT &H3C0,4:OUT &H3C0,2:OUT &H3C0,&H20:END")
            VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
            TRY
                USING VAR display := BasicDisplayControl{}
                display:Size := Size{660,500}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    BasicProgramCodec.Save(program,filename,format)
                    VAR publisher := BasicDisplayPublisher{}
                    VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher,BasicVideoProfile.Parse("ega",64)}
                    VAR session := BasicSession{terminal}
                    Assert.True(session:RunFile(filename,CancellationToken.None))
                    VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                    Assert.Equal((BYTE)5,frame:Pixels[40*320+40])
                    Assert.Equal((BYTE)4,frame:Pixels[40*320+50])
                    display:PresentFrame(frame,TRUE,FALSE)
                    USING VAR raster := DrawDisplay(display)
                    // Sample the interior of each multi-row sprite region.
                    Assert.Equal(BasicVideoPalette.Ega[5],raster:GetPixel(100,116):ToArgb())
                    Assert.Equal(BasicVideoPalette.Ega[2],raster:GetPixel(112,116):ToArgb())
                NEXT
            FINALLY
                File.Delete(filename)
            END TRY
        })
    END METHOD

    [Fact];
    PUBLIC METHOD LanguageSemanticsReachNativePixelsAndPrinterInEveryProgramFormat() AS VOID
        RunOnSta({ =>
            VAR fixture := Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase5Language.bas")
            VAR program := BasicProgramCodec.Load(fixture)
            VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".BAS")
            TRY
                USING VAR display := BasicDisplayControl{}
                display:Size := Size{660,500}
                FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                    BasicProgramCodec.Save(program,filename,format)
                    FOREACH doubleMath AS LOGIC IN <LOGIC>{FALSE,TRUE}
                        USING VAR spool := MemoryStream{}
                        VAR publisher := BasicDisplayPublisher{}
                        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
                        VAR session := BasicSession{terminal,BasicPrinters{spool},doubleMath}
                        Assert.True(session:RunFile(filename,CancellationToken.None))
                        VAR expected := IIF(doubleMath,"PHASE5 DOUBLE","PHASE5 SINGLE")+e"\r\n0.02\r\nAAABBAAA\r\n .5\r\n"
                        Assert.Equal(BasicText.Encode(expected),spool:ToArray())
                        VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                        VAR secondColor := IIF(doubleMath,3,2)
                        Assert.Equal((BYTE)4,frame:Pixels[100*320+80])
                        Assert.Equal((BYTE)secondColor,frame:Pixels[100*320+240])
                        display:PresentFrame(frame,TRUE,FALSE)
                        USING VAR raster := DrawDisplay(display)
                        Assert.Equal(BasicVideoPalette.Ega[4],raster:GetPixel(100,100):ToArgb())
                        Assert.Equal(BasicVideoPalette.Ega[secondColor],raster:GetPixel(500,100):ToArgb())
                    NEXT
                NEXT
            FINALLY
                File.Delete(filename)
            END TRY
        })
    END METHOD

    [Fact];
    PUBLIC METHOD FileServicesReachNativePixelsAndDataFilesInEveryProgramFormat() AS VOID
        RunOnSta({ =>
            VAR fixturePath := Path.Combine(AppContext.BaseDirectory,"Fixtures")
            VAR program := BasicProgramCodec.Load(Path.Combine(fixturePath,"Phase6Files.bas"))
            VAR nextProgram := BasicProgramCodec.Load(Path.Combine(fixturePath,"Phase6Next.bas"))
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase6-"):FullName
                VAR filename := Path.Combine(folder,"MAIN.BAS")
                VAR nextFilename := Path.Combine(folder,"NEXT.BAS")
                VAR workFolder := Path.Combine(folder,"WORK")
                TRY
                    BasicProgramCodec.Save(program,filename,format)
                    BasicProgramCodec.Save(nextProgram,nextFilename,format)
                    USING VAR spool := MemoryStream{}
                    VAR publisher := BasicDisplayPublisher{}
                    VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,publisher}
                    VAR executable := Environment.GetEnvironmentVariable("ComSpec") ?? "cmd.exe"
                    VAR options := BasicHostOptions{<STRING>{"--mount","A="+folder,"--drive","A","--shell",executable,"/F:4","/S:256"}}:SessionOptions
                    USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                    Assert.True(session:RunFile(filename,CancellationToken.None))
                    Assert.True(session:ExitRequested)
                    Assert.Equal(BasicText.Encode(e"PHASE6 OK\r\n"),spool:ToArray())
                    Assert.Equal(BasicText.Encode(e"\"A,B\",123\r\n 1.25\r\n"+((CHAR)26):ToString()),File.ReadAllBytes(Path.Combine(workFolder,"TEXT.DAT")))
                    Assert.Equal(<BYTE>{0,0,0,0,0,0,0,0,65,88,32,32,32,32,32,90},File.ReadAllBytes(Path.Combine(workFolder,"REC.DAT")))
                    Assert.False(File.Exists(Path.Combine(workFolder,"SEQ.DAT")))
                    Assert.False(File.Exists(Path.Combine(workFolder,"TEMP")))
                    Assert.False(Directory.Exists(Path.Combine(workFolder,"EMPTY")))
                    Assert.Equal(80,terminal:ScreenValue(1,1,FALSE))
                    VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                    Assert.Equal((BYTE)4,frame:Pixels[100*320+80])
                    Assert.Equal((BYTE)2,frame:Pixels[100*320+240])
                    display:PresentFrame(frame,TRUE,FALSE)
                    USING VAR raster := DrawDisplay(display)
                    Assert.Equal(BasicVideoPalette.Ega[4],raster:GetPixel(100,150):ToArgb())
                    Assert.Equal(BasicVideoPalette.Ega[2],raster:GetPixel(500,150):ToArgb())
                FINALLY
                    IF Directory.Exists(workFolder)
                        FOREACH dataPath AS STRING IN Directory.EnumerateFiles(workFolder)
                            File.Delete(dataPath)
                        NEXT
                        VAR emptyFolder := Path.Combine(workFolder,"EMPTY")
                        IF Directory.Exists(emptyFolder)
                            Directory.Delete(emptyFolder)
                        ENDIF
                        Directory.Delete(workFolder)
                    ENDIF
                    File.Delete(filename)
                    File.Delete(nextFilename)
                    Directory.Delete(folder)
                END TRY
            NEXT
        })
    END METHOD

    [Fact];
    PUBLIC METHOD LightPenUsesTheRenderedViewportAndReleasesOutsideIt() AS VOID
        RunOnSta({ =>
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
            USING VAR session := BasicSession{terminal}
            USING VAR display := BasicDisplayControl{}
            display:PenInput := session:PeripheralInput
            display:Size := Size{660,500}
            Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:PEN ON",CancellationToken.None))
            display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
            Assert.True(display:PostPenPosition(Point{100,100},TRUE))
            Assert.True(session:SubmitLine("IF PEN(0)<>-1 OR PEN(1)<>45 OR PEN(2)<>37 OR PEN(3)<>-1 THEN ERROR 5",CancellationToken.None))
            Assert.False(display:PostPenPosition(Point{0,0},FALSE))
            Assert.True(session:SubmitLine("IF PEN(0)<>0 OR PEN(3)<>0 THEN ERROR 5",CancellationToken.None))
            display:Size := Size{400,240}
            Assert.True(display:PostPenPosition(Point{200,120},TRUE))
            Assert.True(session:SubmitLine("IF ABS(PEN(4)-160)>1 OR ABS(PEN(5)-100)>1 THEN ERROR 5",CancellationToken.None))
            Assert.True(session:SubmitLine("SCREEN 9",CancellationToken.None))
            display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
            Assert.True(session:SubmitLine("IF PEN(3)<>0 THEN ERROR 5",CancellationToken.None))
        })
    END METHOD

    [Fact];
    PUBLIC METHOD DeviceEventsAndGuestPortsReachTheNativeRasterInEveryProgramFormat() AS VOID
        RunOnSta({ =>
            VAR fixturePath := Path.Combine(AppContext.BaseDirectory,"Fixtures","Phase7Devices.bas")
            VAR program := BasicProgramCodec.Load(fixturePath)
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
            endpoints:Add(1,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
            endpoints:Add(2,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
            FOREACH format AS BasicProgramFormat IN <BasicProgramFormat>{BasicProgramFormat.Ascii,BasicProgramFormat.Tokenized,BasicProgramFormat.@@Protected}
                VAR folder := Directory.CreateTempSubdirectory("xsbasic-phase7-"):FullName
                VAR filename := Path.Combine(folder,"MAIN.BAS")
                TRY
                    BasicProgramCodec.Save(program,filename,format)
                    USING VAR spool := MemoryStream{}
                    USING VAR transcript := StringWriter{}
                    VAR publisher := BasicDisplayPublisher{}
                    VAR terminal := BasicTextTerminal{TextReader.Null,transcript,publisher}
                    VAR peripherals := BasicPeripheralOptions{DeviceFixtureClock{},NULL,16,endpoints}
                    VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
                    USING VAR session := BasicSession{terminal,BasicPrinters{spool},FALSE,options}
                    USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(4)}
                    Assert.True(session:RunFile(filename,cancellation:Token),format:ToString()+" "+transcript:ToString()+BasicText.Decode(spool:ToArray()))
                    Assert.True(session:ExitRequested)
                    Assert.Equal(BasicText.Encode(e"PHASE7 OK\r\n"),spool:ToArray())
                    VAR frame := Assert.IsType<BasicIndexedSnapshot>(publisher:Latest)
                    Assert.Equal((BYTE)4,frame:Pixels[100*320+80])
                    Assert.Equal((BYTE)2,frame:Pixels[100*320+160])
                    Assert.Equal((BYTE)1,frame:Pixels[100*320+240])
                    display:PresentFrame(frame,TRUE,FALSE)
                    USING VAR raster := DrawDisplay(display)
                    Assert.Equal(BasicVideoPalette.Ega[4],raster:GetPixel(100,250):ToArgb())
                    Assert.Equal(BasicVideoPalette.Ega[2],raster:GetPixel(330,250):ToArgb())
                    Assert.Equal(BasicVideoPalette.Ega[1],raster:GetPixel(550,250):ToArgb())
                FINALLY
                    File.Delete(filename)
                    Directory.Delete(folder)
                END TRY
            NEXT
        })
    END METHOD

    [Theory];
    [InlineData("mda",0)];
    [InlineData("cga",0)];
    [InlineData("ega",64)];
    [InlineData("ega",128)];
    [InlineData("ega",256)];
    [InlineData("ega-mono",64)];
    [InlineData("ega-mono",128)];
    [InlineData("ega-mono",256)];
    PUBLIC METHOD ReferenceModeMatrixRendersActualFrames(profileName AS STRING, kibibytes AS INT) AS VOID
        RunOnSta({ =>
            VAR profile := IIF(kibibytes == 0,BasicVideoProfile.Parse(profileName),BasicVideoProfile.Parse(profileName,kibibytes))
            VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
            USING VAR session := BasicSession{terminal}
            USING VAR display := BasicDisplayControl{}
            display:Size := Size{660,500}
            Assert.True(session:SubmitLine("SCREEN 0:KEY OFF:COLOR 9,0,0:LOCATE 13,1:PRINT STRING$(80,219);",CancellationToken.None))
            display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
            USING VAR textRaster := DrawDisplay(display)
            VAR textColor := IIF(profile:IsMonochrome,-16777216+0x00FF00,-16777216+0x5555FF)
            Assert.Equal(textColor,textRaster:GetPixel(330,250):ToArgb())
            VAR modes := List<INT>{}
            IF profile:Adapter == BasicVideoAdapter.Cga
                modes:AddRange(<INT>{1,2})
            ELSEIF profile:Adapter == BasicVideoAdapter.EgaColor
                modes:AddRange(<INT>{1,2,7,8,9})
            ELSEIF profile:Adapter == BasicVideoAdapter.EgaMonochrome .AND. kibibytes >= 128
                modes:Add(10)
            ENDIF
            FOREACH screenMode AS INT IN modes
                Assert.True(session:SubmitLine("SCREEN "+screenMode:ToString(CultureInfo.InvariantCulture)+":KEY OFF",CancellationToken.None))
                VAR mode := terminal:Mode
                VAR source := "LINE (0,0)-("+ (mode:PixelWidth-1):ToString(CultureInfo.InvariantCulture)+","+(mode:PixelHeight-1):ToString(CultureInfo.InvariantCulture)+"),1,BF"
                Assert.True(session:SubmitLine(source,CancellationToken.None))
                VAR expected := IIF(screenMode == 1,-16777216+0x55FFFF,-1)
                IF profile:IsEga
                    Assert.True(session:SubmitLine("PALETTE 1,"+(mode:ColorCount-1):ToString(CultureInfo.InvariantCulture),CancellationToken.None))
                    expected := IIF(profile:IsMonochrome,-16777216+0x00FF00,-1)
                ENDIF
                display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
                USING VAR raster := DrawDisplay(display)
                Assert.Equal(expected,raster:GetPixel(330,250):ToArgb())
                IF mode:PageCount > 1
                    Assert.True(session:SubmitLine("SCREEN ,,1,0:CLS",CancellationToken.None))
                    display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
                    USING VAR hiddenPageRaster := DrawDisplay(display)
                    Assert.Equal(expected,hiddenPageRaster:GetPixel(330,250):ToArgb())
                    Assert.True(session:SubmitLine("PCOPY 0,1:SCREEN ,,1,1",CancellationToken.None))
                    display:PresentFrame(terminal:CaptureDisplaySnapshot(),TRUE,FALSE)
                    USING VAR copiedRaster := DrawDisplay(display)
                    Assert.Equal(expected,copiedRaster:GetPixel(330,250):ToArgb())
                ENDIF
            NEXT
        })
    END METHOD

    PRIVATE STATIC METHOD DrawDisplay(display AS BasicDisplayControl) AS Bitmap
        VAR canvas := Bitmap{display:Width,display:Height}
        display:DrawToBitmap(canvas,Rectangle{Point.Empty,display:Size})
        RETURN canvas
    END METHOD

    PRIVATE STATIC METHOD AssertPixel(expected AS Color, canvas AS Bitmap, x AS INT, y AS INT) AS VOID
        Assert.Equal(expected:ToArgb(),canvas:GetPixel(x,y):ToArgb())
    END METHOD

    PRIVATE STATIC METHOD RunOnSta(action AS Action) AS VOID
        LOCAL failure AS ExceptionDispatchInfo?
        failure := NULL
        VAR worker := Thread{{ =>
            TRY
                action()
            CATCH ex AS Exception
                failure := ExceptionDispatchInfo.Capture(ex)
            END TRY
        }}
        worker:IsBackground := TRUE
        worker:SetApartmentState(ApartmentState.STA)
        worker:Start()
        Assert.True(worker:Join(TimeSpan.FromSeconds(10)))
        failure?:Throw()
    END METHOD
END CLASS
