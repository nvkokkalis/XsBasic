USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS VideoPortTests
    [Fact];
    PUBLIC METHOD CgaModeDefaultsAndRawPortWritesHaveIndependentBiosRegisters() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // IBM PC/XT BIOS M7: modes 1,3,4,5,6 use 28,29,2A,2E,1E.
        // Mode 6 initializes the color select to 3Fh.
        Assert.True(session:SubmitLine("DEF SEG=0:IF PEEK(&H449)<>3 OR PEEK(&H465)<>&H29 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("WIDTH 40:IF PEEK(&H449)<>1 OR PEEK(&H465)<>&H28 OR PEEK(&H410)<>&H20 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 1,0:COLOR 2,0:KEY OFF:PSET(0,0),1:IF PEEK(&H449)<>4 OR PEEK(&H465)<>&H2A OR PEEK(&H466)<>&H12 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("OUT &H3D9,&H20:OUT &H3D8,&H16:IF PEEK(&H449)<>4 OR PEEK(&H465)<>&H2A OR PEEK(&H466)<>&H12 OR POINT(0,0)<>1 THEN ERROR 5",cancel))
        Assert.Equal(BasicVideoPalette.Ega[0],terminal:CaptureDisplaySnapshot():Palette[1])
        Assert.True(session:SubmitLine("OUT &H3D8,&H1E:POKE &H465,0:POKE &H466,0",cancel))
        Assert.Equal(BasicVideoPalette.Ega[3],terminal:CaptureDisplaySnapshot():Palette[1])
        Assert.True(session:SubmitLine("IF PEEK(&H465)<>0 OR PEEK(&H466)<>0 OR POINT(0,0)<>1 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 1,1:IF PEEK(&H449)<>5 OR PEEK(&H465)<>&H2E THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 2,0:IF PEEK(&H449)<>6 OR PEEK(&H465)<>&H1E OR PEEK(&H466)<>&H3F THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 2,1:IF PEEK(&H449)<>6 OR PEEK(&H465)<>&H1E OR PEEK(&H466)<>&H3F THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("OUT &H3D9,4:IF PEEK(&H466)<>&H3F THEN ERROR 5",cancel))
        Assert.Equal(BasicVideoPalette.Ega[4],terminal:CaptureDisplaySnapshot():Palette[1])
    END METHOD

    [Fact];
    PUBLIC METHOD EgaIndexedPlanesLatchesAndRasterRegisters() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        // IBM EGA sequencer map mask and graphics-controller read map select.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:DEF SEG=&HA000:OUT &H3C4,2:OUT &H3C5,4:POKE 0,&H80:IF POINT(0,0)<>4 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("OUT &H3CE,4:OUT &H3CF,2:IF PEEK(0)<>&H80 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("OUT &H3CF,0:IF PEEK(0)<>0 THEN ERROR 5",cancel))
        // Write mode 2 expands the low four host bits into four planes.
        Assert.True(session:SubmitLine("OUT &H3C4,2:OUT &H3C5,15:OUT &H3CE,5:OUT &H3CF,2:POKE 2,5:IF POINT(16,0)<>5 OR POINT(23,0)<>5 THEN ERROR 5",cancel))
        // A read fills the latches; set/reset plus the bit mask preserves
        // the first four pixels and replaces the other four.
        Assert.True(session:SubmitLine("Q%=PEEK(2):OUT &H3CE,0:OUT &H3CF,2:OUT &H3CE,1:OUT &H3CF,15:OUT &H3CE,8:OUT &H3CF,15:OUT &H3CE,5:OUT &H3CF,0:POKE 2,0",cancel))
        Assert.True(session:SubmitLine("IF POINT(16,0)<>5 OR POINT(19,0)<>5 OR POINT(20,0)<>2 OR POINT(23,0)<>2 THEN ERROR 5",cancel))
        // Read mode 1 compares the four planes and returns matching bits.
        Assert.True(session:SubmitLine("OUT &H3CE,2:OUT &H3CF,2:OUT &H3CE,7:OUT &H3CF,15:OUT &H3CE,5:OUT &H3CF,8:IF PEEK(2)<>15 THEN ERROR 5",cancel))
        // Write mode 1 transfers the already-loaded latches to another byte.
        Assert.True(session:SubmitLine("OUT &H3CE,5:OUT &H3CF,1:POKE 3,0:IF POINT(24,0)<>5 OR POINT(31,0)<>2 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD EgaRawPaletteWritesAndDisplayPlaneEnableRecolorSnapshots() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 9:KEY OFF:PSET(0,0),4",cancel))
        VAR previous := terminal:CaptureDisplaySnapshot()
        // Reading status initializes the address/data flip-flop. Setting
        // bit 5 of the address register returns palette access to the display.
        Assert.True(session:SubmitLine("Q%=INP(&H3DA):OUT &H3C0,4:OUT &H3C0,63:OUT &H3C0,&H20",cancel))
        VAR recolored := terminal:CaptureDisplaySnapshot()
        Assert.Equal(-1,recolored:Palette[4])
        Assert.Equal(BasicVideoPalette.Ega[4],previous:Palette[4])
        Assert.True(session:SubmitLine("Q%=INP(&H3DA):OUT &H3C0,&H32:OUT &H3C0,1:IF POINT(0,0)<>4 THEN ERROR 5",cancel))
        Assert.Equal(BasicVideoPalette.Ega[0],terminal:CaptureDisplaySnapshot():Palette[4])
        Assert.True(session:SubmitLine("OUT &H3C0,&H32:OUT &H3C0,15:PALETTE 4,2",cancel))
        Assert.Equal(BasicVideoPalette.Ega[2],terminal:CaptureDisplaySnapshot():Palette[4])
    END METHOD

    [Fact];
    PUBLIC METHOD EgaFontPlaneAndCharacterMapsChangeActualGlyphMasks() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 0:KEY OFF:DEF SEG=&HA000:OUT &H3C4,2:OUT &H3C5,4:OUT &H3C4,4:OUT &H3C5,7:OUT &H3CE,4:OUT &H3CF,2:OUT &H3CE,5:OUT &H3CF,0:OUT &H3CE,6:OUT &H3CF,4",cancel))
        Assert.True(session:SubmitLine("POKE 65*32,&H80:POKE 8192+65*32,&HFF:IF PEEK(8192+65*32)<>&HFF THEN ERROR 5",cancel))
        // Select map A=1 and B=0, then restore text odd/even addressing.
        Assert.True(session:SubmitLine("OUT &H3C4,3:OUT &H3C5,4:OUT &H3C4,2:OUT &H3C5,3:OUT &H3C4,4:OUT &H3C5,3:OUT &H3CE,5:OUT &H3CF,&H10:OUT &H3CE,6:OUT &H3CF,&HE",cancel))
        Assert.True(session:SubmitLine("DEF SEG=&HB800:POKE 0,65:POKE 1,7:POKE 2,65:POKE 3,15",cancel))
        VAR frame := terminal:CaptureSnapshot()
        Assert.Equal(0x80,frame:Font:RowMask(65,0))
        Assert.Equal(0xFF,frame:AlternateFont:RowMask(65,0))
        VAR pixels := INT[]{frame:Mode:PixelWidth*frame:Mode:PixelHeight}
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,FALSE)
        Assert.Equal(BasicVideoPalette.Ega[7],pixels[0])
        Assert.Equal(BasicVideoPalette.Ega[0],pixels[1])
        Assert.Equal(BasicVideoPalette.Ega[7],pixels[15])
    END METHOD

    [Fact];
    PUBLIC METHOD CrtcStartAndCursorRegistersControlVisibleText() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("KEY OFF:DEF SEG=&HB800:POKE 0,65:POKE 2,66:POKE 4,67:OUT &H3D4,13:OUT &H3D5,1:IF SCREEN(1,1)<>65 THEN ERROR 5",cancel))
        Assert.Equal((BYTE)66,terminal:CaptureSnapshot():Characters[0])
        Assert.Equal(66,terminal:VisibleScreenValue(1,1,FALSE))
        Assert.True(session:SubmitLine("OUT &H3D4,14:OUT &H3D5,0:OUT &H3D4,15:OUT &H3D5,2:OUT &H3D4,10:OUT &H3D5,0:OUT &H3D4,11:OUT &H3D5,7",cancel))
        VAR frame := terminal:CaptureSnapshot()
        Assert.True(frame:CursorVisible)
        Assert.Equal(0,frame:CursorRow)
        Assert.Equal(1,frame:CursorColumn)
        Assert.True(session:SubmitLine("OUT &H3D4,10:OUT &H3D5,32",cancel))
        Assert.False(terminal:CaptureSnapshot():CursorVisible)
        Assert.True(session:SubmitLine("SCREEN 0,,0,0",cancel))
        Assert.Equal((BYTE)65,terminal:CaptureSnapshot():Characters[0])
    END METHOD

    [Fact];
    PUBLIC METHOD EgaDisplayStartAndBlinkModeAffectPresentation() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 7,,1,0:KEY OFF:PSET(0,0),12:OUT &H3D4,12:OUT &H3D5,&H20:OUT &H3D4,13:OUT &H3D5,0",cancel))
        Assert.Equal(0,terminal:VisiblePage)
        Assert.Equal((BYTE)12,((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()):Pixels[0])
        Assert.True(session:SubmitLine("OUT &H3D4,12:IF INP(&H3D5)<>&H20 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 0:DEF SEG=&HB800:POKE 0,65:POKE 1,&H87:Q%=INP(&H3DA):OUT &H3C0,&H30:OUT &H3C0,0",cancel))
        VAR frame := terminal:CaptureSnapshot()
        Assert.False(frame:Blinks(0x87))
        Assert.Equal(BasicVideoPalette.Ega[8],frame:BackgroundColor(0x87))
    END METHOD

    [Fact];
    PUBLIC METHOD CgaColorAndModePortsDoNotDisturbStoredPixelAttributes() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 1:DEF SEG=0:COLOR 2,0:IF PEEK(&H466)<>&H12 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:PSET(0,0),1:OUT &H3D9,&H12",cancel))
        Assert.Equal(BasicVideoPalette.Ega[2],terminal:CaptureDisplaySnapshot():Palette[0])
        Assert.Equal(BasicVideoPalette.Ega[10],terminal:CaptureDisplaySnapshot():Palette[1])
        Assert.True(session:SubmitLine("OUT &H3D9,&H20:OUT &H3D8,&H1E:IF POINT(0,0)<>1 THEN ERROR 5",cancel))
        Assert.Equal(BasicVideoPalette.Ega[4],terminal:CaptureDisplaySnapshot():Palette[2])
        Assert.True(session:SubmitLine("OUT &H3D8,&H16",cancel))
        Assert.Equal(BasicVideoPalette.Ega[0],terminal:CaptureDisplaySnapshot():Palette[2])
    END METHOD

    [Fact];
    PUBLIC METHOD RetraceUsesInjectableClockAndWaitIsCancellable() AS VOID
        VAR videoClock := DisplayTestClock{}
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega,videoClock}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("IF (INP(&H3DA) AND 8)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("WAIT &H3DA,8,8",cancel))
        videoClock:Advance(16)
        Assert.True(session:SubmitLine("IF (INP(&H3DA) AND 8)<>8 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("WAIT &H3DA,8",cancel))
        USING VAR cancellation := CancellationTokenSource{30}
        Assert.False(session:SubmitLine("WAIT &H1234,1",cancellation:Token))
        Assert.True(cancellation:IsCancellationRequested)
        Assert.True(session:SubmitLine("IF INP(&H1234)<>0 THEN ERROR 5",cancel))
    END METHOD
END CLASS
