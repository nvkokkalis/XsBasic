USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

PUBLIC ABSTRACT CLASS BasicDisplaySnapshot
    PUBLIC PROPERTY Revision AS INT64 AUTO GET
    PUBLIC PROPERTY Mode AS BasicDisplayMode AUTO GET
    PUBLIC PROPERTY ActivePage AS INT AUTO GET
    PUBLIC PROPERTY VisiblePage AS INT AUTO GET
    PUBLIC PROPERTY Palette AS ImmutableArray<INT> AUTO GET
    PUBLIC PROPERTY Border AS INT AUTO GET
    PUBLIC PROPERTY BorderColor AS INT
        GET
            RETURN Palette[Border]
        END GET
    END PROPERTY

    PROTECTED CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, palette AS ImmutableArray<INT>, border AS INT)
        IF active < 0 .OR. active >= mode:PageCount .OR. visible < 0 .OR. visible >= mode:PageCount
            THROW ArgumentOutOfRangeException{"page"}
        ENDIF
        IF palette:IsDefaultOrEmpty .OR. palette:Length > 256 .OR. border < 0 .OR. border >= palette:Length
            THROW ArgumentOutOfRangeException{"palette"}
        ENDIF
        SELF:Revision := revision
        SELF:Mode := mode
        ActivePage := active
        VisiblePage := visible
        SELF:Palette := palette
        SELF:Border := border
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicIndexedSnapshot INHERIT BasicDisplaySnapshot
    PUBLIC PROPERTY Pixels AS ImmutableArray<BYTE> AUTO GET

    PUBLIC CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, pixels AS BYTE[], palette AS INT[], border AS INT)
        SUPER(revision,mode,active,visible,ImmutableArray.CreateRange<INT>(palette),border)
        IF pixels:Length != mode:PixelWidth*mode:PixelHeight
            THROW ArgumentException{"Pixel data does not match the display dimensions."}
        ENDIF
        SELF:Pixels := ImmutableArray.CreateRange<BYTE>(pixels)
        FOREACH colorIndex AS BYTE IN SELF:Pixels
            IF colorIndex >= SELF:Palette:Length
                THROW ArgumentException{"Pixel index exceeds the palette."}
            ENDIF
        NEXT
    END CONSTRUCTOR
END CLASS

// Packed colors use the ARGB format understood by the desktop bitmap adapter.
PUBLIC STATIC CLASS BasicVideoPalette
    PUBLIC STATIC PROPERTY Ega AS ImmutableArray<INT> AUTO GET := ImmutableArray.CreateRange<INT>(<INT>{;
        -16777216, -16777216+0x0000AA, -16777216+0x00AA00, -16777216+0x00AAAA,;
        -16777216+0xAA0000, -16777216+0xAA00AA, -16777216+0xAA5500, -16777216+0xAAAAAA,;
        -16777216+0x555555, -16777216+0x5555FF, -16777216+0x55FF55, -16777216+0x55FFFF,;
        -16777216+0xFF5555, -16777216+0xFF55FF, -16777216+0xFFFF55, -1})
    PUBLIC STATIC PROPERTY Mono AS ImmutableArray<INT> AUTO GET := ImmutableArray.CreateRange<INT>(<INT>{;
        -16777216,-16777216+0x00AA00,-16777216+0x00AA00,-16777216+0x00AA00,;
        -16777216+0x00AA00,-16777216+0x00AA00,-16777216+0x00AA00,-16777216+0x00AA00,;
        -16777216,-16777216+0x00FF00,-16777216+0x00FF00,-16777216+0x00FF00,;
        -16777216+0x00FF00,-16777216+0x00FF00,-16777216+0x00FF00,-16777216+0x00FF00})
END CLASS
