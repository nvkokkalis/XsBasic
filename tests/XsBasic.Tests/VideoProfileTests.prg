USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS VideoProfileTests
    [Theory];
    [InlineData("ega",1,320,200,40,4,1)];
    [InlineData("ega",2,640,200,80,2,1)];
    [InlineData("ega",7,320,200,40,16,8)];
    [InlineData("ega",8,640,200,80,16,4)];
    [InlineData("ega",9,640,350,80,16,2)];
    [InlineData("ega-mono",10,640,350,80,4,2)];
    [InlineData("cga",1,320,200,40,4,1)];
    [InlineData("cga",2,640,200,80,2,1)];
    PUBLIC METHOD StandardGraphicsModeGeometry(profileName AS STRING, screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, colors AS INT, pages AS INT) AS VOID
        // GW-BASIC SCREEN table: maximum-memory EGA and standard CGA modes.
        VAR selected := BasicVideoProfile.Parse(profileName):GetMode(screenMode,80)
        Assert.Equal(pixelWidth,selected:PixelWidth)
        Assert.Equal(pixelHeight,selected:PixelHeight)
        Assert.Equal(columns,selected:Columns)
        Assert.Equal(25,selected:Rows)
        Assert.Equal(colors,selected:AttributeCount)
        Assert.Equal(pages,selected:PageCount)
        Assert.Equal(selected:CellWidth,selected:Font:Width)
        Assert.Equal(selected:CellHeight,selected:Font:Height)
    END METHOD

    [Fact];
    PUBLIC METHOD AdapterModeAndHostOptionValidation() AS VOID
        Assert.Same(BasicVideoProfile.Ega,BasicHostOptions{STRING[]{0}}:VideoProfile)
        VAR options := BasicHostOptions{<STRING>{"demo.bas","--video","CGA","--printer","demo.prn"}}
        Assert.Same(BasicVideoProfile.Cga,options:VideoProfile)
        Assert.Equal("demo.bas",options:ProgramPath)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--video","ega","--video","mda"}} })
        Assert.Throws<BasicRuntimeException>({ => BasicVideoProfile.Cga:GetMode(9,80) })
        Assert.Throws<BasicRuntimeException>({ => BasicVideoProfile.Mda:GetMode(1,80) })
        Assert.Throws<BasicRuntimeException>({ => BasicVideoProfile.Ega:GetMode(10,80) })
        Assert.Throws<BasicRuntimeException>({ => BasicVideoProfile.EgaMono:GetMode(7,80) })
        Assert.Equal(65536,BasicHostOptions{<STRING>{"--video-memory","64","--video","ega"}}:VideoProfile:VideoMemory)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--video","cga","--video-memory","64"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--video-memory","192"}} })
    END METHOD

    [Theory];
    [InlineData("ega",64,7,2,16,16)];
    [InlineData("ega",128,7,4,16,16)];
    [InlineData("ega",64,8,1,16,16)];
    [InlineData("ega",128,8,2,16,16)];
    [InlineData("ega",64,9,1,4,16)];
    [InlineData("ega",128,9,1,16,64)];
    [InlineData("ega-mono",128,10,1,4,9)];
    PUBLIC METHOD DocumentedEgaMemoryCapacity(profileName AS STRING, kibibytes AS INT, screenMode AS INT, pages AS INT, attributes AS INT, colors AS INT) AS VOID
        VAR selected := BasicVideoProfile.Parse(profileName,kibibytes):GetMode(screenMode,80)
        Assert.Equal(pages,selected:PageCount)
        Assert.Equal(attributes,selected:AttributeCount)
        Assert.Equal(colors,selected:ColorCount)
        Assert.Throws<BasicRuntimeException>({ => BasicVideoProfile.Parse("ega-mono",64):GetMode(10,80) })
    END METHOD

    [Fact];
    PUBLIC METHOD AdapterTextGeometryAndPageValidation() AS VOID
        VAR cga := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR session := BasicSession{cga}
        Assert.Equal(640,cga:Mode:PixelWidth)
        Assert.True(session:SubmitLine("WIDTH 40",CancellationToken.None))
        Assert.Equal(320,cga:Mode:PixelWidth)
        Assert.Equal(200,cga:Mode:PixelHeight)
        Assert.Equal(1,cga:PageCount)
        Assert.False(session:SubmitLine("SCREEN 0,,1,0",CancellationToken.None))
        VAR mda := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Mda}
        VAR monoSession := BasicSession{mda}
        Assert.Equal(720,mda:Mode:PixelWidth)
        Assert.Equal(9,mda:Mode:Font:Width)
        Assert.Equal(350,mda:Mode:PixelHeight)
        Assert.False(monoSession:SubmitLine("WIDTH 40",CancellationToken.None))
        Assert.Equal(80,mda:Width)
    END METHOD

    [Fact];
    PUBLIC METHOD MonochromeAttributesAndFontsRenderUnderlinedAndReverseText() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Mda}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"COLOR 1:PRINT \" \";:COLOR 0,7:PRINT \" \";",CancellationToken.None))
        VAR frame := terminal:CaptureSnapshot()
        VAR pixels := INT[]{frame:Mode:PixelWidth*frame:Mode:PixelHeight}
        BasicFrameRenderer.RenderInto(frame,pixels,TRUE,FALSE)
        Assert.Equal(BasicVideoPalette.Mono[0],pixels[0])
        Assert.Equal(BasicVideoPalette.Mono[7],pixels[13*720+8])
        Assert.Equal(BasicVideoPalette.Mono[7],pixels[9])
        Assert.Equal(0x1ff,BasicBitmapFont.Mda9x14:RowMask(219,0))
        Assert.Equal(0xff,BasicBitmapFont.Cga8x8:RowMask(219,0))
        Assert.Equal(0x1ff,BasicBitmapFont.Ega9x14:RowMask(219,0))
    END METHOD
END CLASS
