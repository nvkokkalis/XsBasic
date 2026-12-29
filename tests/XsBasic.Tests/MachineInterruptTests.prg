USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS InterruptRegisters
    INTERNAL PROPERTY AX AS INT AUTO GET SET
    INTERNAL PROPERTY BX AS INT AUTO GET SET
    INTERNAL PROPERTY CX AS INT AUTO GET SET
    INTERNAL PROPERTY DX AS INT AUTO GET SET
    INTERNAL PROPERTY SI AS INT AUTO GET SET
    INTERNAL PROPERTY DI AS INT AUTO GET SET
    INTERNAL PROPERTY ES AS INT AUTO GET SET := BasicDataSegment.DefaultSegment
    INTERNAL PROPERTY DS AS INT AUTO GET SET := BasicDataSegment.DefaultSegment
    INTERNAL PROPERTY Flags AS INT AUTO GET SET := Basic8086.InterruptFlag
    INTERNAL PROPERTY Carry AS LOGIC => (Flags & Basic8086.CarryFlag) != 0
    INTERNAL PROPERTY Zero AS LOGIC => (Flags & Basic8086.ZeroFlag) != 0

    INTERNAL CONSTRUCTOR(ax := 0 AS INT, bx := 0 AS INT, cx := 0 AS INT, dx := 0 AS INT, si := 0 AS INT, di := 0 AS INT, es := BasicDataSegment.DefaultSegment AS INT, ds := BasicDataSegment.DefaultSegment AS INT, flags := Basic8086.InterruptFlag AS INT)
        SELF:AX := ax
        SELF:BX := bx
        SELF:CX := cx
        SELF:DX := dx
        SELF:SI := si
        SELF:DI := di
        SELF:ES := es
        SELF:DS := ds
        SELF:Flags := flags
    END CONSTRUCTOR

    INTERNAL METHOD Bytes() AS BYTE[]
        VAR values := <INT>{AX,BX,CX,DX,SI,DI,ES,DS,Flags}
        VAR buffer := BYTE[]{values:Length*2}
        FOR VAR index := 0 UPTO values:Length-1
            BasicValueBytes.WriteWord(buffer,index*2,values[index])
        NEXT
        RETURN buffer
    END METHOD

    INTERNAL METHOD Read(buffer AS BYTE[]) AS VOID
        AX := BasicValueBytes.ReadWord(buffer,0)
        BX := BasicValueBytes.ReadWord(buffer,2)
        CX := BasicValueBytes.ReadWord(buffer,4)
        DX := BasicValueBytes.ReadWord(buffer,6)
        SI := BasicValueBytes.ReadWord(buffer,8)
        DI := BasicValueBytes.ReadWord(buffer,10)
        ES := BasicValueBytes.ReadWord(buffer,12)
        DS := BasicValueBytes.ReadWord(buffer,14)
        Flags := BasicValueBytes.ReadWord(buffer,16)
    END METHOD
END CLASS

// Exercise each firmware entry through instructions and the ordinary machine
// call gateway. A small wrapper loads and saves registers using CS overrides
// so it can observe returned DS/ES and FLAGS before restoring BASIC's frame.
INTERNAL SEALED CLASS MachineInterruptFixture IMPLEMENTS IDisposable
    INTERNAL CONST CodeSegment := 0x5000 AS INT
    PRIVATE CONST EntryOffset := 0x100 AS INT
    PRIVATE CONST RegisterOffset := 0x200 AS INT
    INTERNAL PROPERTY Runtime AS BasicRuntime AUTO GET

    INTERNAL CONSTRUCTOR(terminal AS BasicTextTerminal, options := NULL AS BasicSessionOptions?, printers := NULL AS BasicPrinters?)
        Runtime := BasicRuntime{BasicVariables{options ?? BasicSessionOptions{codePage := terminal:CodePage}},terminal,printers ?? BasicPrinters{NULL,terminal:CodePage}}
    END CONSTRUCTOR

    INTERNAL METHOD Execute(vector AS INT, registers AS InterruptRegisters) AS InterruptRegisters
        VAR bytes := List<BYTE>{<BYTE>{0x1E,0x06}}
        VAR codes := <INT>{0,3,1,2,6,7}
        FOR VAR index := 0 UPTO codes:Length-1
            Direct(bytes,0x8B,codes[index],RegisterOffset+index*2)
        NEXT
        Direct(bytes,0x8E,0,RegisterOffset+12)
        Direct(bytes,0x8E,3,RegisterOffset+14)
        Direct(bytes,0xFF,6,RegisterOffset+16)
        bytes:Add(0x9D)
        bytes:AddRange(<BYTE>{0xCD,(BYTE)vector})
        FOR VAR index := 0 UPTO codes:Length-1
            Direct(bytes,0x89,codes[index],RegisterOffset+index*2)
        NEXT
        Direct(bytes,0x8C,0,RegisterOffset+12)
        Direct(bytes,0x8C,3,RegisterOffset+14)
        bytes:Add(0x9C)
        Direct(bytes,0x8F,0,RegisterOffset+16)
        bytes:AddRange(<BYTE>{0x07,0x1F,0xCB})
        SELF:Write(EntryOffset,bytes:ToArray())
        SELF:Write(RegisterOffset,registers:Bytes())
        Runtime:GuestMemory:Segment := CodeSegment
        Runtime:Machine:Call(EntryOffset,Array.Empty<INT>(),FALSE,CancellationToken.None)
        VAR result := InterruptRegisters{}
        result:Read(SELF:Read(RegisterOffset,18))
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD Direct(bytes AS List<BYTE>, opcode AS INT, registerCode AS INT, address AS INT) AS VOID
        bytes:AddRange(<BYTE>{0x2E,(BYTE)opcode,(BYTE)(registerCode*8+6),(BYTE)(address & 255),(BYTE)(address >> 8)})
    END METHOD

    INTERNAL METHOD Write(address AS INT, bytes AS BYTE[]) AS VOID
        Runtime:GuestMemory:WriteBlock(CodeSegment,address,bytes,CancellationToken.None)
    END METHOD

    INTERNAL METHOD Read(address AS INT, count AS INT) AS BYTE[]
        RETURN Runtime:GuestMemory:ReadBlock(CodeSegment,address,count,CancellationToken.None)
    END METHOD

    INTERNAL METHOD PutString(address AS INT, value AS STRING, terminator := 0 AS BYTE) AS VOID
        VAR bytes := List<BYTE>{Runtime:CodePage:Encode(value)}
        bytes:Add(terminator)
        SELF:Write(address,bytes:ToArray())
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        TRY
            Runtime:Files:CloseAll()
        FINALLY
            TRY
                Runtime:Machine:Dispose()
            FINALLY
                Runtime:Peripherals:Dispose()
            END TRY
        END TRY
    END METHOD
END CLASS

PUBLIC CLASS MachineInterruptTests
    [Fact];
    PUBLIC METHOD BiosTextFunctionsUsePhysicalPagesAndCursorPositions() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        USING VAR fixture := MachineInterruptFixture{terminal}
        fixture:Execute(0x10,InterruptRegisters{AX := 1})
        VAR mode := fixture:Execute(0x10,InterruptRegisters{AX := 0x0F00})
        Assert.Equal(0x2801,mode:AX)
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0100,CX := 0x0607})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0200,BX := 0x100,DX := 0x0203})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0501})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0941,BX := 0x011E,CX := 3})
        VAR position := fixture:Execute(0x10,InterruptRegisters{AX := 0x0300,BX := 0x100})
        Assert.Equal(0x0203,position:DX)
        Assert.Equal(0x0607,position:CX)
        Assert.Equal(0x1E41,fixture:Execute(0x10,InterruptRegisters{AX := 0x0800,BX := 0x100}):AX)
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0A42,BX := 0x100,CX := 1})
        Assert.Equal(0x1E42,fixture:Execute(0x10,InterruptRegisters{AX := 0x0800,BX := 0x100}):AX)
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0E43,BX := 0x107})
        Assert.Equal(67,terminal:Video:VisibleScreenValue(3,4,FALSE))
        Assert.Equal(0x0204,fixture:Execute(0x10,InterruptRegisters{AX := 0x0300,BX := 0x100}):DX)
        Assert.Contains("C",output:ToString())
        // Bit 7 of the EGA mode request preserves adapter memory.
        fixture:Execute(0x10,InterruptRegisters{AX := 0x81})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0501})
        Assert.Equal(67,terminal:Video:VisibleScreenValue(3,4,FALSE))
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0600,BX := 0x2F00,CX := 0x0203,DX := 0x0205})
        Assert.Equal(32,terminal:Video:VisibleScreenValue(3,4,FALSE))
        Assert.Equal(0x2F,terminal:Video:VisibleScreenValue(3,4,TRUE))
        // Scroll down and up within a two-row rectangle using physical
        // coordinates, including the correct blanking attribute.
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0200,BX := 0x100,DX := 0x0102})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0944,BX := 0x107,CX := 1})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0701,BX := 0x1700,CX := 0x0102,DX := 0x0202})
        Assert.Equal(68,terminal:Video:VisibleScreenValue(3,3,FALSE))
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0601,BX := 0x1700,CX := 0x0102,DX := 0x0202})
        Assert.Equal(68,terminal:Video:VisibleScreenValue(2,3,FALSE))
    END METHOD

    [Fact];
    PUBLIC METHOD BiosGraphicsPixelAndPaletteServicesReachTheAdapter() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        USING VAR fixture := MachineInterruptFixture{terminal}
        fixture:Execute(0x10,InterruptRegisters{AX := 0x000D})
        Assert.Equal(7,terminal:Mode:ScreenMode)
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0C05,CX := 12,DX := 8})
        fixture:Execute(0x10,InterruptRegisters{AX := 0x0C83,CX := 12,DX := 8})
        Assert.Equal(6,fixture:Execute(0x10,InterruptRegisters{AX := 0x0D00,CX := 12,DX := 8}):AX & 255)
        Assert.Equal(6,(INT)terminal:Video:ReadActivePixel(12,8))
        fixture:Execute(0x10,InterruptRegisters{AX := 0x1000,BX := 0x3F06})
        Assert.Equal(-1,terminal:CaptureDisplaySnapshot():Palette[6])
        fixture:Execute(0x10,InterruptRegisters{AX := 0x1001,BX := 0x3F00})
        VAR palette := BYTE[]{17}
        palette[6] := 2
        palette[16] := 4
        fixture:Write(0x300,palette)
        fixture:Execute(0x10,InterruptRegisters{AX := 0x1002,ES := MachineInterruptFixture.CodeSegment,DX := 0x300})
        Assert.Equal(BasicVideoPalette.EgaColor(2),terminal:CaptureDisplaySnapshot():Palette[6])
        fixture:Execute(0x10,InterruptRegisters{AX := 0x1003,BX := 0})
        Assert.False(terminal:Video:Ports:BlinkEnabled)
    END METHOD

    [Theory];
    [InlineData("cga",4,1)];
    [InlineData("cga",6,2)];
    [InlineData("mda",7,0)];
    [InlineData("ega-mono",15,10)];
    [InlineData("ega",16,9)];
    PUBLIC METHOD BiosModeSelectionRespectsTheConfiguredAdapter(profile AS STRING, biosMode AS INT, screenMode AS INT) AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Parse(profile)}
        USING VAR fixture := MachineInterruptFixture{terminal}
        fixture:Execute(0x10,InterruptRegisters{AX := biosMode})
        Assert.Equal(screenMode,terminal:Mode:ScreenMode)
        Assert.Equal(biosMode,fixture:Execute(0x10,InterruptRegisters{AX := 0x0F00}):AX & 255)
        IF biosMode == 4
            fixture:Execute(0x10,InterruptRegisters{AX := 0x0B00,BX := 4})
            Assert.Equal(4,terminal:Background)
        ENDIF
    END METHOD

    [Fact];
    PUBLIC METHOD BiosKeyboardPeekAndReadUseRawScanWordsAndFlags() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,keyboard,BasicVideoProfile.Ega}
        USING VAR fixture := MachineInterruptFixture{terminal}
        keyboard:Post(BasicKeyStroke{(BYTE)65,(BYTE)0x1E,(BYTE)2})
        keyboard:Post(BasicKeyStroke{(BYTE)0,(BYTE)59,(BYTE)0})
        VAR peek := fixture:Execute(0x16,InterruptRegisters{AX := 0x0100})
        Assert.False(peek:Zero)
        Assert.Equal(0x1E41,peek:AX)
        Assert.Equal(peek:AX,fixture:Execute(0x16,InterruptRegisters{AX := 0x0100}):AX)
        Assert.Equal(peek:AX,fixture:Execute(0x16,InterruptRegisters{AX := 0}):AX)
        Assert.Equal(0x3B00,fixture:Execute(0x16,InterruptRegisters{AX := 0}):AX)
        Assert.True(fixture:Execute(0x16,InterruptRegisters{AX := 0x0100}):Zero)
        keyboard:Post(BasicKeyStroke{(BYTE)66,(BYTE)0x30,(BYTE)2})
        Assert.Equal(2,fixture:Execute(0x16,InterruptRegisters{AX := 0x0200}):AX & 255)
    END METHOD

    [Fact];
    PUBLIC METHOD BiosClockEquipmentAndPrinterShareTheSessionDevices() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR options := BasicSessionOptions{peripherals := BasicPeripheralOptions{clockSource}}
        VAR printers := BasicPrinters{}
        USING VAR fixture := MachineInterruptFixture{terminal,options,printers}
        Assert.Equal(640,fixture:Execute(0x12,InterruptRegisters{}):AX)
        VAR equipment := fixture:Execute(0x11,InterruptRegisters{}):AX
        Assert.Equal(equipment,(INT)fixture:Runtime:GuestMemory:ReadByte(0x40,0x10,CancellationToken.None)+256*(INT)fixture:Runtime:GuestMemory:ReadByte(0x40,0x11,CancellationToken.None))
        fixture:Execute(0x1A,InterruptRegisters{AX := 0x0100,CX := 1,DX := 0x2345})
        VAR ticks := fixture:Execute(0x1A,InterruptRegisters{})
        Assert.Equal(1,ticks:CX)
        Assert.Equal(0x2345,ticks:DX)
        fixture:Runtime:Peripherals:Clock:SetTime("23:59:59.95")
        clockSource:Advance(100)
        Assert.Equal(1,fixture:Execute(0x1A,InterruptRegisters{}):AX & 255)
        Assert.Equal(0,fixture:Execute(0x1A,InterruptRegisters{}):AX & 255)
        fixture:Execute(0x17,InterruptRegisters{AX := 0x0100})
        fixture:Execute(0x17,InterruptRegisters{AX := 0x0041})
        Assert.Equal(<BYTE>{65},printers:GetPort(1):GetBytes())
        Assert.Equal(0x90,(fixture:Execute(0x17,InterruptRegisters{AX := 0x0200}):AX >> 8) & 0x90)
    END METHOD

    [Fact];
    PUBLIC METHOD DosConsoleFunctionsAndDateTimeUseTheGuestState() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{StringReader{e"AB\r"},output}
        USING VAR fixture := MachineInterruptFixture{terminal}
        Assert.Equal(255,fixture:Execute(0x21,InterruptRegisters{AX := 0x0B00}):AX & 255)
        VAR input := fixture:Execute(0x21,InterruptRegisters{AX := 0x0600,DX := 255})
        Assert.False(input:Zero)
        Assert.Equal(65,input:AX & 255)
        Assert.Equal(66,fixture:Execute(0x21,InterruptRegisters{AX := 0x0100}):AX & 255)
        Assert.Equal(13,fixture:Execute(0x21,InterruptRegisters{AX := 0x0800}):AX & 255)
        Assert.True(fixture:Execute(0x21,InterruptRegisters{AX := 0x0600,DX := 255}):Zero)
        fixture:PutString(0x300,"HELLO",(BYTE)0x24)
        Assert.Equal(0x24,fixture:Execute(0x21,InterruptRegisters{AX := 0x0900,DS := MachineInterruptFixture.CodeSegment,DX := 0x300}):AX & 255)
        Assert.Equal("BHELLO",output:ToString())
        Assert.Equal(0x1E03,fixture:Execute(0x21,InterruptRegisters{AX := 0x3000}):AX)
        Assert.Equal(0,fixture:Execute(0x21,InterruptRegisters{AX := 0x2B00,CX := 2024,DX := 0x021D}):AX & 255)
        VAR currentDate := fixture:Execute(0x21,InterruptRegisters{AX := 0x2A00})
        Assert.Equal(2024,currentDate:CX)
        Assert.Equal(0x021D,currentDate:DX)
        Assert.Equal(255,fixture:Execute(0x21,InterruptRegisters{AX := 0x2B00,CX := 2023,DX := 0x021D}):AX & 255)
        Assert.Equal(0,fixture:Execute(0x21,InterruptRegisters{AX := 0x2D00,CX := 0x0C22,DX := 0x383C}):AX & 255)
        VAR currentTime := fixture:Execute(0x21,InterruptRegisters{AX := 0x2C00})
        Assert.Equal(0x0C22,currentTime:CX)
        Assert.Equal(0x38,currentTime:DX >> 8)
    END METHOD

    [Fact];
    PUBLIC METHOD DosBufferedInputEditsAndTerminatesTheGuestBuffer() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{StringReader{e"A\bBC\r"},output}
        USING VAR fixture := MachineInterruptFixture{terminal}
        fixture:Write(0x300,<BYTE>{5,0,0,0,0,0,0})
        fixture:Execute(0x21,InterruptRegisters{AX := 0x0A00,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
        Assert.Equal(<BYTE>{5,2,66,67,13},fixture:Read(0x300,5))
        Assert.Contains(e"A\b \bBC\r\n",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DosHandleTransfersShareMountedFilesAndReturnCarryErrors() AS VOID
        VAR folder := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
        Directory.CreateDirectory(folder)
        TRY
            VAR mappedDrives := Dictionary<CHAR,STRING>{}
            mappedDrives:Add('A',folder)
            VAR options := BasicSessionOptions{mounts := mappedDrives,defaultDrive := 'A'}
            USING VAR fixture := MachineInterruptFixture{BasicTextTerminal{TextReader.Null,TextWriter.Null},options}
            fixture:PutString(0x300,e"A:\\MACHINE.DAT")
            VAR created := fixture:Execute(0x21,InterruptRegisters{AX := 0x3C00,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.False(created:Carry)
            VAR number := created:AX
            VAR dataBytes := <BYTE>{0,26,255,13,10}
            fixture:Write(0x400,dataBytes)
            Assert.Equal(5,fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := number,CX := 5,DS := MachineInterruptFixture.CodeSegment,DX := 0x400}):AX)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x4200,BX := number}):Carry)
            Assert.Equal(5,fixture:Execute(0x21,InterruptRegisters{AX := 0x3F00,BX := number,CX := 5,DS := MachineInterruptFixture.CodeSegment,DX := 0x420}):AX)
            Assert.Equal(dataBytes,fixture:Read(0x420,5))
            VAR seek := fixture:Execute(0x21,InterruptRegisters{AX := 0x4202,BX := number,CX := 0xFFFF,DX := 0xFFFE})
            Assert.False(seek:Carry)
            Assert.Equal(3,seek:AX)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := number,CX := 0}):Carry)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x3E00,BX := number}):Carry)
            Assert.Equal(<BYTE>{0,26,255},File.ReadAllBytes(Path.Combine(folder,"MACHINE.DAT")))
            fixture:PutString(0x300,"MISSING.DAT")
            VAR missing := fixture:Execute(0x21,InterruptRegisters{AX := 0x3D01,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.True(missing:Carry)
            Assert.Equal(2,missing:AX)
            Assert.False(File.Exists(Path.Combine(folder,"MISSING.DAT")))
            Assert.Equal(2,fixture:Execute(0x21,InterruptRegisters{AX := 0x5900}):AX)
            fixture:PutString(0x300,"MACHINE.DAT")
            fixture:Runtime:Files:Open(1,"MACHINE.DAT",BasicFileMode.Random,FileAccess.ReadWrite,BasicFileSharing.DenyAll,128)
            VAR denied := fixture:Execute(0x21,InterruptRegisters{AX := 0x3D40,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.True(denied:Carry)
            Assert.Equal(32,denied:AX)
            fixture:Runtime:Files:Close(1)
            VAR opened := fixture:Execute(0x21,InterruptRegisters{AX := 0x3D00,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.False(opened:Carry)
            Assert.True(fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := opened:AX,CX := 1,DS := MachineInterruptFixture.CodeSegment,DX := 0x400}):Carry)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x3E00,BX := opened:AX}):Carry)
            fixture:PutString(0x300,"READONLY.DAT")
            VAR readOnlyFile := fixture:Execute(0x21,InterruptRegisters{AX := 0x3C00,CX := 1,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.False(readOnlyFile:Carry)
            Assert.Equal(1,fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := readOnlyFile:AX,CX := 1,DS := MachineInterruptFixture.CodeSegment,DX := 0x400}):AX)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x3E00,BX := readOnlyFile:AX}):Carry)
            Assert.True((File.GetAttributes(Path.Combine(folder,"READONLY.DAT")) & FileAttributes.ReadOnly) != 0)
            VAR cannotWrite := fixture:Execute(0x21,InterruptRegisters{AX := 0x3D01,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.True(cannotWrite:Carry)
            Assert.Equal(5,cannotWrite:AX)
        FINALLY
            IF File.Exists(Path.Combine(folder,"MACHINE.DAT"))
                File.Delete(Path.Combine(folder,"MACHINE.DAT"))
            ENDIF
            VAR readOnlyPath := Path.Combine(folder,"READONLY.DAT")
            IF File.Exists(readOnlyPath)
                File.SetAttributes(readOnlyPath,FileAttributes.Normal)
                File.Delete(readOnlyPath)
            ENDIF
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DosDrivesAndBinaryPathsUseTheSelectedCodePage() AS VOID
        VAR root := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
        VAR firstDrive := Path.Combine(root,"A")
        VAR otherDrive := Path.Combine(root,"D")
        Directory.CreateDirectory(firstDrive)
        Directory.CreateDirectory(otherDrive)
        VAR name := e"\u0394\u039F\u039A\u0399\u039C\u0397.BIN"
        VAR fullPath := Path.Combine(otherDrive,name)
        TRY
            VAR page := BasicCodePage.Get(737)
            VAR mapped := Dictionary<CHAR,STRING>{}
            mapped:Add('A',firstDrive)
            mapped:Add('D',otherDrive)
            VAR options := BasicSessionOptions{mounts := mapped,defaultDrive := 'A',codePage := page}
            USING VAR output := StringWriter{}
            VAR terminal := BasicTextTerminal{TextReader.Null,output,BasicVideoProfile.Ega,NULL,TRUE,outputRedirected := TRUE,codePage := page}
            USING VAR fixture := MachineInterruptFixture{terminal,options}
            Assert.Equal(0,fixture:Execute(0x21,InterruptRegisters{AX := 0x1900}):AX & 255)
            Assert.True((fixture:Execute(0x21,InterruptRegisters{AX := 0x0E00,DX := 3}):AX & 255) >= 4)
            Assert.Equal(3,fixture:Execute(0x21,InterruptRegisters{AX := 0x1900}):AX & 255)
            fixture:Execute(0x21,InterruptRegisters{AX := 0x0E00,DX := 26})
            Assert.Equal(3,fixture:Execute(0x21,InterruptRegisters{AX := 0x1900}):AX & 255)
            fixture:PutString(0x300,name)
            VAR created := fixture:Execute(0x21,InterruptRegisters{AX := 0x3C00,DS := MachineInterruptFixture.CodeSegment,DX := 0x300})
            Assert.False(created:Carry)
            VAR number := created:AX
            // DOS handles, like the interrupt vectors, survive CLEAR/RUN.
            fixture:Runtime:ClearLanguageState()
            VAR greekBytes := <BYTE>{0x80,0x98,0xE1,0xAA}
            fixture:Write(0x400,greekBytes)
            Assert.Equal(4,fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := number,CX := 4,DS := MachineInterruptFixture.CodeSegment,DX := 0x400}):AX)
            Assert.False(fixture:Execute(0x21,InterruptRegisters{AX := 0x3E00,BX := number}):Carry)
            Assert.Equal(greekBytes,File.ReadAllBytes(fullPath))
            Assert.Equal(4,fixture:Execute(0x21,InterruptRegisters{AX := 0x4000,BX := 1,CX := 4,DS := MachineInterruptFixture.CodeSegment,DX := 0x400}):AX)
            Assert.Equal(page:Decode(greekBytes),output:ToString())
        FINALLY
            IF File.Exists(fullPath)
                File.Delete(fullPath)
            ENDIF
            Directory.Delete(firstDrive)
            Directory.Delete(otherDrive)
            Directory.Delete(root)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DosVectorsAndGuestHandlersCanChainToSyntheticFirmware() AS VOID
        USING VAR fixture := MachineInterruptFixture{BasicTextTerminal{TextReader.Null,TextWriter.Null}}
        VAR equipment := fixture:Execute(0x11,InterruptRegisters{}):AX
        VAR original := fixture:Execute(0x21,InterruptRegisters{AX := 0x3511})
        // PUSHF; CALL FAR original handler; INC AX; IRET.
        fixture:Write(0x500,<BYTE>{0x9C,0x9A,(BYTE)(original:BX & 255),(BYTE)(original:BX >> 8),(BYTE)(original:ES & 255),(BYTE)(original:ES >> 8),0x40,0xCF})
        fixture:Execute(0x21,InterruptRegisters{AX := 0x2511,DS := MachineInterruptFixture.CodeSegment,DX := 0x500})
        Assert.Equal(equipment+1,fixture:Execute(0x11,InterruptRegisters{}):AX)
        VAR vector := fixture:Execute(0x21,InterruptRegisters{AX := 0x3511})
        Assert.Equal(0x500,vector:BX)
        Assert.Equal(MachineInterruptFixture.CodeSegment,vector:ES)
        fixture:Write(0x520,<BYTE>{0xB8,0x34,0x12,0xCF})
        fixture:Runtime:GuestMemory:WriteBlock(0,0x60*4,<BYTE>{0x20,0x05,0,0x50},CancellationToken.None)
        Assert.Equal(0x1234,fixture:Execute(0x60,InterruptRegisters{}):AX)
        VAR failure := Assert.Throws<BasicRuntimeException>({ => fixture:Execute(0x13,InterruptRegisters{}) })
        Assert.Equal(73,failure:Code)
        Assert.Contains("Unsupported interrupt 13h",failure:Diagnostic)
        Assert.Equal(0x1234,fixture:Execute(0x60,InterruptRegisters{}):AX)
    END METHOD
END CLASS
