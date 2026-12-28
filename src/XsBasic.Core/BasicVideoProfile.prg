USING System
NAMESPACE XsBasic.Core

PUBLIC ENUM BasicVideoAdapter
    Mda
    Cga
    EgaColor
    EgaMonochrome
END ENUM

// One adapter profile is selected when a BASIC session is created.
PUBLIC SEALED CLASS BasicVideoProfile
    PUBLIC PROPERTY Adapter AS BasicVideoAdapter AUTO GET
    PUBLIC PROPERTY Name AS STRING AUTO GET
    PUBLIC PROPERTY VideoMemory AS INT AUTO GET
    PUBLIC PROPERTY RefreshHz AS INT AUTO GET
    PUBLIC PROPERTY IsMonochrome AS LOGIC => Adapter == BasicVideoAdapter.Mda .OR. Adapter == BasicVideoAdapter.EgaMonochrome
    PUBLIC PROPERTY IsEga AS LOGIC => Adapter == BasicVideoAdapter.EgaColor .OR. Adapter == BasicVideoAdapter.EgaMonochrome
    PUBLIC PROPERTY TextBlinkMilliseconds AS INT => 16000/RefreshHz
    PUBLIC PROPERTY CursorBlinkMilliseconds AS INT => 16000/RefreshHz

    PRIVATE CONSTRUCTOR(adapter AS BasicVideoAdapter, name AS STRING, videoMemory AS INT, refreshHz AS INT)
        SELF:Adapter := adapter
        SELF:Name := name
        SELF:VideoMemory := videoMemory
        SELF:RefreshHz := refreshHz
    END CONSTRUCTOR

    PUBLIC STATIC PROPERTY Mda AS BasicVideoProfile AUTO GET := BasicVideoProfile{BasicVideoAdapter.Mda,"mda",4096,50}
    PUBLIC STATIC PROPERTY Cga AS BasicVideoProfile AUTO GET := BasicVideoProfile{BasicVideoAdapter.Cga,"cga",16384,60}
    PUBLIC STATIC PROPERTY Ega AS BasicVideoProfile AUTO GET := BasicVideoProfile{BasicVideoAdapter.EgaColor,"ega",262144,60}
    PUBLIC STATIC PROPERTY EgaMono AS BasicVideoProfile AUTO GET := BasicVideoProfile{BasicVideoAdapter.EgaMonochrome,"ega-mono",262144,50}

    PUBLIC STATIC METHOD Parse(name AS STRING) AS BasicVideoProfile
        SWITCH name:ToLowerInvariant()
        CASE "mda"
            RETURN Mda
        CASE "cga"
            RETURN Cga
        CASE "ega"
            RETURN Ega
        CASE "ega-mono"
            RETURN EgaMono
        OTHERWISE
            THROW ArgumentException{"Use --video with mda, cga, ega or ega-mono."}
        END SWITCH
    END METHOD

    PUBLIC STATIC METHOD Parse(name AS STRING, videoMemoryKiB AS INT) AS BasicVideoProfile
        VAR selected := Parse(name)
        IF !selected:IsEga .OR. (videoMemoryKiB != 64 .AND. videoMemoryKiB != 128 .AND. videoMemoryKiB != 256)
            THROW ArgumentException{"Use --video-memory 64, 128 or 256 with an EGA profile."}
        ENDIF
        RETURN BasicVideoProfile{selected:Adapter,selected:Name,videoMemoryKiB*1024,selected:RefreshHz}
    END METHOD

    PUBLIC METHOD GetMode(screenMode AS INT, textColumns AS INT, codePage := NULL AS BasicCodePage?) AS BasicDisplayMode
        VAR fonts := BasicCodePageFonts.ForPage(codePage ?? BasicCodePage.Default)
        IF screenMode == 0
            RETURN TextMode(textColumns,fonts)
        ENDIF
        IF IsMonochrome
            IF Adapter == BasicVideoAdapter.EgaMonochrome .AND. screenMode == 10 .AND. VideoMemory >= 131072
                RETURN GraphicsMode(10,640,350,VideoMemory/131072,4,9,fonts:Ega8x14)
            ENDIF
            THROW BasicRuntimeException{5}
        ENDIF
        SWITCH screenMode
        CASE 1
            RETURN GraphicsMode(1,320,200,1,4,16,fonts:Cga8x8)
        CASE 2
            RETURN GraphicsMode(2,640,200,1,2,16,fonts:Cga8x8)
        END SWITCH
        IF Adapter == BasicVideoAdapter.EgaColor
            SWITCH screenMode
            CASE 7
                RETURN GraphicsMode(7,320,200,VideoMemory/32768,16,16,fonts:Cga8x8)
            CASE 8
                RETURN GraphicsMode(8,640,200,VideoMemory/65536,16,16,fonts:Cga8x8)
            CASE 9
                IF VideoMemory == 65536
                    RETURN GraphicsMode(9,640,350,1,4,16,fonts:Ega8x14)
                ENDIF
                RETURN GraphicsMode(9,640,350,VideoMemory/131072,16,64,fonts:Ega8x14)
            END SWITCH
        ENDIF
        THROW BasicRuntimeException{5}
    END METHOD

    PRIVATE METHOD TextMode(columns AS INT, fonts AS BasicCodePageFonts) AS BasicDisplayMode
        IF columns != 40 .AND. columns != 80
            THROW BasicRuntimeException{5}
        ENDIF
        SWITCH Adapter
        CASE BasicVideoAdapter.Mda
            IF columns != 80
                THROW BasicRuntimeException{5}
            ENDIF
            RETURN BasicDisplayMode{SELF,0,720,350,80,1,16,16,fonts:Mda9x14}
        CASE BasicVideoAdapter.EgaMonochrome
            IF columns != 80
                THROW BasicRuntimeException{5}
            ENDIF
            RETURN BasicDisplayMode{SELF,0,720,350,80,4,16,3,fonts:Ega9x14}
        CASE BasicVideoAdapter.Cga
            // SCREEN's BASIC-visible text page count is one on CGA.
            RETURN BasicDisplayMode{SELF,0,columns*8,200,columns,1,16,16,fonts:Cga8x8}
        OTHERWISE
            RETURN BasicDisplayMode{SELF,0,columns*8,350,columns,4,16,16,fonts:Ega8x14}
        END SWITCH
    END METHOD

    PRIVATE METHOD GraphicsMode(screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, pages AS INT, attributes AS INT, colors AS INT, font AS BasicBitmapFont) AS BasicDisplayMode
        RETURN BasicDisplayMode{SELF,screenMode,pixelWidth,pixelHeight,pixelWidth/font:Width,pages,attributes,colors,font}
    END METHOD
END CLASS
