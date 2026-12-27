USING System
USING System.Globalization
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ReferenceGraphicsFormTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD Number(value AS INT) AS STRING
        RETURN value:ToString(CultureInfo.InvariantCulture)
    END METHOD

    PRIVATE STATIC METHOD Pixel(frame AS BasicIndexedSnapshot, x AS INT, y AS INT) AS INT
        RETURN frame:Pixels[y*frame:Mode:PixelWidth+x]
    END METHOD

    [Theory];
    [InlineData("ega",64,1,4,1,16)];
    [InlineData("ega",64,2,2,1,16)];
    [InlineData("ega",64,7,16,2,16)];
    [InlineData("ega",64,8,16,1,16)];
    [InlineData("ega",64,9,4,1,16)];
    [InlineData("ega",128,1,4,1,16)];
    [InlineData("ega",128,2,2,1,16)];
    [InlineData("ega",128,7,16,4,16)];
    [InlineData("ega",128,8,16,2,16)];
    [InlineData("ega",128,9,16,1,64)];
    [InlineData("ega",256,1,4,1,16)];
    [InlineData("ega",256,2,2,1,16)];
    [InlineData("ega",256,7,16,8,16)];
    [InlineData("ega",256,8,16,4,16)];
    [InlineData("ega",256,9,16,2,64)];
    [InlineData("cga",0,1,4,1,0)];
    [InlineData("cga",0,2,2,1,0)];
    [InlineData("ega-mono",128,10,4,1,9)];
    [InlineData("ega-mono",256,10,4,2,9)];
    PUBLIC METHOD EveryGraphicsModeHasReferenceSpriteBytesAndPageIsolation(profileName AS STRING, kibibytes AS INT, screenMode AS INT, attributes AS INT, pages AS INT, colors AS INT) AS VOID
        VAR profile := IIF(kibibytes == 0,BasicVideoProfile.Parse(profileName),BasicVideoProfile.Parse(profileName,kibibytes))
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
        USING VAR session := BasicSession{terminal}
        VAR modeText := Number(screenMode)
        VAR highest := Number(attributes-1)
        Submit(session,"SCREEN "+modeText+":KEY OFF:DIM A%(64),P%(15)")
        Assert.Equal(pages,terminal:PageCount)
        Submit(session,"PSET (8,8),"+highest+":PSET STEP(1,0),1:GET(8,8)-STEP(1,0),A%")
        VAR spriteHeader := IIF(screenMode == 1,4,2)
        Submit(session,"IF A%(0)<>"+Number(spriteHeader)+" OR A%(1)<>1 THEN ERROR 5")
        Submit(session,"V%=VARPTR(A%(0))+4")
        // A two-pixel row contains 11/01 in CGA high bits, 11 in
        // monochrome CGA, or C0h then 80h in separate EGA planes.
        IF screenMode == 1
            Submit(session,"IF PEEK(V%)<>&HD0 THEN ERROR 5")
        ELSEIF screenMode == 2
            Submit(session,"IF PEEK(V%)<>&HC0 THEN ERROR 5")
        ELSE
            Submit(session,"IF PEEK(V%)<>&HC0 OR PEEK(V%+1)<>&H80 THEN ERROR 5")
            IF attributes == 16
                Submit(session,"IF PEEK(V%+2)<>&H80 OR PEEK(V%+3)<>&H80 THEN ERROR 5")
            ENDIF
        ENDIF
        Submit(session,"PUT STEP(4,4),A%:IF POINT(13,12)<>"+highest+" OR POINT(14,12)<>1 THEN ERROR 5")
        Submit(session,"PUT(13,12),A%,XOR:IF POINT(13,12)<>0 OR POINT(14,12)<>0 THEN ERROR 5")
        Submit(session,"PUT(13,12),A%,PSET:PUT(13,12),A%,PRESET:IF POINT(13,12)<>0 OR POINT(14,12)<>"+Number(attributes-2)+" THEN ERROR 5")
        Submit(session,"PUT(13,12),A%,AND:IF POINT(14,12)<>0 THEN ERROR 5")
        Submit(session,"PUT(13,12),A%,OR:IF POINT(13,12)<>"+highest+" OR POINT(14,12)<>1 THEN ERROR 5")

        IF pages > 1
            VAR hiddenPage := Number(pages-1)
            VAR before := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
            Submit(session,"SCREEN ,,"+hiddenPage+",0:PUT(20,20),A%,PSET")
            Assert.Equal(0,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),20,20))
            Submit(session,"PCOPY "+hiddenPage+",0")
            Assert.Equal(attributes-1,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),20,20))
            Assert.Equal(0,Pixel(before,20,20))
            Submit(session,"SCREEN ,,0,"+hiddenPage)
            Assert.Equal(attributes-1,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),20,20))
        ENDIF
        Assert.False(session:SubmitLine("SCREEN ,,"+Number(pages)+",0",CancellationToken.None))

        IF colors > 0
            Submit(session,"PALETTE 1,"+Number(colors-1)+":P%(0)="+Number(colors-1)+":P%(1)=-1:PALETTE USING P%[0]")
            VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
            VAR expected := IIF(screenMode == 10,-16777216+0x00FF00,-1)
            Assert.Equal(expected,frame:Palette[0])
            Assert.Equal(expected,frame:Palette[1])
            Assert.False(session:SubmitLine("PALETTE "+Number(attributes)+",0",CancellationToken.None))
            Assert.False(session:SubmitLine("PALETTE 1,"+Number(colors),CancellationToken.None))
            Assert.Equal(expected,terminal:CaptureDisplaySnapshot():Palette[1])
            Submit(session,"PALETTE")
        ELSE
            Assert.False(session:SubmitLine("PALETTE 0,1",CancellationToken.None))
        ENDIF
    END METHOD

    [Theory];
    [InlineData("mda",0,1,0,"&HB000")];
    [InlineData("cga",0,1,0,"&HB800")];
    [InlineData("ega",64,4,16,"&HB800")];
    [InlineData("ega-mono",64,4,3,"&HB000")];
    [InlineData("ega",128,4,16,"&HB800")];
    [InlineData("ega-mono",128,4,3,"&HB000")];
    [InlineData("ega",256,4,16,"&HB800")];
    [InlineData("ega-mono",256,4,3,"&HB000")];
    PUBLIC METHOD EveryTextProfileSharesScreenAndGuestVideoBytes(profileName AS STRING, kibibytes AS INT, pages AS INT, colors AS INT, segment AS STRING) AS VOID
        VAR profile := IIF(kibibytes == 0,BasicVideoProfile.Parse(profileName),BasicVideoProfile.Parse(profileName,kibibytes))
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
        USING VAR session := BasicSession{terminal}
        Submit(session,e"SCREEN 0:KEY OFF:COLOR 9,0,0:PRINT \"X\";")
        Assert.Equal(pages,terminal:PageCount)
        Submit(session,"DEF SEG="+segment+":IF PEEK(0)<>88 OR PEEK(1)<>9 OR SCREEN(1,1)<>88 OR SCREEN(1,1,1)<>9 THEN ERROR 5")
        Submit(session,"POKE 0,89:IF SCREEN(1,1)<>89 THEN ERROR 5")
        IF colors > 0
            Submit(session,"PALETTE 9,"+Number(colors-1))
            Assert.Equal(IIF(profile:IsMonochrome,-16777216+0x00FF00,-1),terminal:CaptureSnapshot():ForegroundColor((BYTE)9))
        ELSE
            Assert.False(session:SubmitLine("PALETTE 0,1",CancellationToken.None))
        ENDIF
    END METHOD

    [Fact];
    PUBLIC METHOD LastLogicalGraphicsCoordinatesSurviveTextMode() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Submit(session,"IF POINT(0)<>0 OR POINT(2)<>0 OR PMAP(4,0)<>0 THEN ERROR 5")
        Submit(session,"SCREEN 7:VIEW(10,20)-(110,120):WINDOW SCREEN(0,0)-(10,10):PSET(3,4),5")
        Submit(session,"IF POINT(0)<>30 OR POINT(1)<>40 OR POINT(2)<>3 OR POINT(3)<>4 THEN ERROR 5")
        Submit(session,"SCREEN 0:IF POINT(0)<>30 OR POINT(1)<>40 OR POINT(2)<>3 OR POINT(3)<>4 THEN ERROR 5")
        Assert.False(session:SubmitLine("PRINT POINT(0,0)",CancellationToken.None))
        Submit(session,"SCREEN 7:IF POINT(0)<>160 OR POINT(1)<>100 OR POINT(2)<>160 OR POINT(3)<>100 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ColorOverridesAndOptionalGraphicsOperandsMatchTheReference() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        USING VAR session := BasicSession{terminal}
        Submit(session,"SCREEN 1:KEY OFF:COLOR 31,0,1")
        Assert.Equal(-1,terminal:CaptureDisplaySnapshot():Palette[0])
        Assert.Equal(-16777216+0x00AAAA,terminal:CaptureDisplaySnapshot():Palette[1])
        Submit(session,"SCREEN 1,0:COLOR ,1")
        Assert.Equal(-16777216+0xAA00AA,terminal:CaptureDisplaySnapshot():Palette[2])
        // The behavioral reference requires an argument. Microsoft's
        // manual describes default colors, so bare COLOR needs a 3.23 probe.
        Assert.False(session:SubmitLine("COLOR",CancellationToken.None))
        Submit(session,"SCREEN 7:COLOR 5,15,255:VIEW(10,10)-(30,30),,2")
        Assert.Equal(5,terminal:Foreground)
        Assert.Equal(-16777216+0xAAAAAA,terminal:CaptureDisplaySnapshot():Palette[0])
        Submit(session,"PSET(1,1):PRESET STEP(1,0):LINE STEP(1,1)-STEP(2,2),,BF,0")
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,9,10))
        Assert.Equal(5,Pixel(frame,11,11))
        Assert.Equal(0,Pixel(frame,12,11))
        Assert.Equal(5,Pixel(frame,13,12))
        Assert.Equal(5,Pixel(frame,15,14))
        Submit(session,"CIRCLE STEP(2,2),2,,0,3.141593,1:VIEW:WINDOW")
        Assert.False(session:SubmitLine("LINE (1,1)-(2,2),",CancellationToken.None))
        Assert.False(session:SubmitLine("CIRCLE(10,10),2,",CancellationToken.None))
    END METHOD
END CLASS

