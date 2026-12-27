USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS VideoMemoryTests
    [Fact];
    PUBLIC METHOD MdaAndCgaTextBytesAreInterleavedAndAliased() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Mda}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("KEY OFF:DEF SEG=&HB000:POKE 0,65:POKE 1,&H70:IF SCREEN(1,1)<>65 OR SCREEN(1,1,1)<>&H70 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE 4096,66:IF PEEK(0)<>66 THEN ERROR 5",cancel))
        Assert.Equal((BYTE)66,terminal:CaptureSnapshot():Characters[0])
        VAR cga := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR cgaSession := BasicSession{cga}
        Assert.True(cgaSession:SubmitLine("KEY OFF:DEF SEG=&HB800:POKE 0,67:POKE 1,&H1E:IF SCREEN(1,1)<>67 OR SCREEN(1,1,1)<>&H1E THEN ERROR 5",cancel))
        Assert.Equal((BYTE)0x1E,cga:CaptureSnapshot():Attributes[0])
    END METHOD

    [Fact];
    PUBLIC METHOD CgaGraphicsUsePackedEvenAndOddScanlineBanks() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // IBM CGA byte-addressing: four 2-bit pixels per byte and the odd
        // scanlines start in the second 8 KiB bank.
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:DEF SEG=&HB800:PSET(0,0),3:PSET(1,0),2:PSET(0,1),1:IF PEEK(0)<>&HE0 OR PEEK(8192)<>&H40 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE 8192,&H1B:IF POINT(0,1)<>0 OR POINT(1,1)<>1 OR POINT(2,1)<>2 OR POINT(3,1)<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE 16384,&H80:IF POINT(0,0)<>2 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 2:POKE 0,&H81:IF POINT(0,0)<>1 OR POINT(7,0)<>1 OR POINT(1,0)<>0 THEN ERROR 5",cancel))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)1,frame:Pixels[7])
    END METHOD

    [Fact];
    PUBLIC METHOD EgaPagesAndPcopySharePackedPlaneAddresses() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Parse("ega",64)}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:DEF SEG=&HA000:POKE 0,&H80:PSET(1,0),3:IF POINT(0,0)<>15 OR PEEK(0)<>&HC0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 7,,1,0:POKE 8192,&H40:POKE 16192,&H33:IF POINT(0,0)<>0 OR POINT(1,0)<>15 THEN ERROR 5",cancel))
        VAR firstFrame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)15,firstFrame:Pixels[0])
        Assert.True(session:SubmitLine("PCOPY 1,0:IF PEEK(8000)<>&H33 THEN ERROR 5",cancel))
        VAR copied := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)0,copied:Pixels[0])
        Assert.Equal((BYTE)15,copied:Pixels[1])
        Assert.Equal((BYTE)15,firstFrame:Pixels[0])
        Assert.False(session:SubmitLine("SCREEN 7,,2,0",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD BaseEgaChainsPhysicalMapsInScreenNine() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Parse("ega",64)}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // IBM EGA mode 10h with 64 KiB chains pairs of physical maps.
        Assert.True(session:SubmitLine("SCREEN 9:KEY OFF:DEF SEG=&HA000:PSET(0,0),1:PSET(8,0),2:IF PEEK(0)<>&H80 OR PEEK(1)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE 1,&H40:IF POINT(9,0)<>3 OR POINT(8,0)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE 32768,&H20:IF POINT(2,0)<>3 THEN ERROR 5",cancel))
        Assert.Equal(4,terminal:CaptureDisplaySnapshot():Palette:Length)
        Assert.False(session:SubmitLine("PALETTE 4,0",cancel))
        Assert.False(session:SubmitLine("SCREEN 9,,1,0",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD BiosVideoInformationFollowsTheSelectedModeAndPage() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Parse("ega",128)}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 7,,2,1:KEY OFF:DEF SEG=0:IF PEEK(&H449)<>&H0D OR PEEK(&H44A)<>40 OR PEEK(&H44D)<>32 OR PEEK(&H44F)<>32 OR PEEK(&H462)<>1 OR PEEK(&H487)<>32 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DEF SEG=&HF000:IF PEEK(&HFA6E+65*8)<>"+BasicBitmapFont.Cga8x8:RowMask(65,0):ToString()+" THEN ERROR 5",cancel))
    END METHOD
END CLASS
