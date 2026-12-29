USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS CpuMemoryTests
    [Fact];
    PUBLIC METHOD WordAndInstructionFetchesWrapSegmentOffsetsAndPhysicalAddresses() AS VOID
        VAR bus := FlatCpuTestBus{}
        VAR processor := Basic8086{bus}
        processor:WriteWord(0x6000,0xFFFF,0xA55A)
        Assert.Equal((BYTE)0x5A,bus:ReadMemory(0x6FFFF))
        Assert.Equal((BYTE)0xA5,bus:ReadMemory(0x60000))
        Assert.Equal((BYTE)0,bus:ReadMemory(0x70000))
        Assert.Equal(0xA55A,processor:ReadWord(0x6000,0xFFFF))

        processor:WriteWord(0xFFFF,0x000F,0x1234)
        Assert.Equal((BYTE)0x34,bus:ReadMemory(0xFFFFF))
        Assert.Equal((BYTE)0x12,bus:ReadMemory(0))
        Assert.Equal(0x1234,processor:ReadWord(0xFFFF,0x000F))

        // MOV AX,imm16 crosses the offset boundary between immediate bytes.
        processor:CS := 0x6000
        processor:IP := 0xFFFE
        bus:WriteMemory(0x6FFFE,0xB8)
        processor:Step()
        Assert.Equal(0xA55A,processor:AX)
        Assert.Equal(1,processor:IP)
    END METHOD

    [Fact];
    PUBLIC METHOD WordTransfersRetainDeviceAndBasicMemoryBoundaries() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega}
        USING VAR fixture := MachineInterruptFixture{terminal}
        VAR runtime := fixture:Runtime
        VAR memory := runtime:GuestMemory
        VAR data := runtime:Variables:Memory
        VAR processor := Basic8086{BasicMachineBus{memory,runtime:Ports,CancellationToken.None}}

        // The second byte of this word belongs to the BIOS keyboard.
        processor:WriteWord(0x40,0x16,0xA55A)
        Assert.Equal(0xA55A,processor:ReadWord(0x40,0x16))
        Assert.Equal((BYTE)0xA5,memory:ReadPhysicalByte(0x417,CancellationToken.None))

        VAR dataBase := BasicDataSegment.DefaultSegment*16
        processor:WriteWord(BasicDataSegment.DefaultSegment-1,15,0xBEEF)
        Assert.Equal((BYTE)0xEF,memory:ReadPhysicalByte(dataBase-1,CancellationToken.None))
        Assert.Equal((BYTE)0xBE,data:Bytes[0])
        Assert.Equal(0xBEEF,processor:ReadWord(BasicDataSegment.DefaultSegment-1,15))
        processor:WriteWord(BasicDataSegment.DefaultSegment,65535,0x3456)
        Assert.Equal((BYTE)0x56,data:Bytes[65535])
        Assert.Equal((BYTE)0x34,data:Bytes[0])

        memory:AcceptProgram()
        processor:WriteWord(0x6000,0x100,0x1234)
        Assert.False(memory:ProgramDirty)
        processor:WriteWord(BasicDataSegment.DefaultSegment,data:ProgramOrigin,0xABCD)
        Assert.True(memory:ProgramDirty)
        Assert.Equal(0xABCD,processor:ReadWord(BasicDataSegment.DefaultSegment,data:ProgramOrigin))

        terminal:SelectScreen(7,0,0,0)
        // A word straddles the last conventional RAM byte and EGA aperture.
        processor:WriteWord(0x9FFF,15,0x805A)
        Assert.Equal((BYTE)0x5A,memory:ReadPhysicalByte(0x9FFFF,CancellationToken.None))
        Assert.Equal(0x805A,processor:ReadWord(0x9FFF,15))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)15,frame:Pixels[0])
    END METHOD

    [Fact];
    PUBLIC METHOD WordWritesInvalidateLiveVariableMetadata() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        // Read the name word through the live argument pointer, replace the
        // first name byte, and preserve the adjacent descriptor byte.
        MachineCodeTests.Install(session,0x5000,0x100,"5589E58B76068B44FD2500FF0D43008944FD5DCA0200")
        MachineCodeTests.Submit(session,"A%=&H1234:T%=&H100:CALL T%(A%)")
        MachineCodeTests.Submit(session,"IF C%<>&H1234 OR A%<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD EgaWordReadsLoadTheSecondBytesLatchesBeforeWordWrites() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        MachineCodeTests.Submit(session,"SCREEN 7:KEY OFF:PSET(0,0),1:PSET(8,0),4:OUT &H3CE,4:OUT &H3CF,2")
        // Read both bytes, save AX in conventional RAM, and select EGA
        // write mode 1 so the final word copies the second byte's latches.
        MachineCodeTests.Install(session,0x5000,0x100,"1EB800A08ED8A100002EA30002BACE03B80501EFC706020000001FCB")
        MachineCodeTests.Submit(session,"T%=&H100:CALL T%:IF PEEK(512)<>0 OR PEEK(513)<>128 THEN ERROR 5")
        MachineCodeTests.Submit(session,"IF POINT(16,0)<>4 OR POINT(24,0)<>4 OR POINT(17,0)<>0 OR POINT(25,0)<>0 THEN ERROR 5")
    END METHOD
END CLASS
