USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

PUBLIC ABSTRACT CLASS BasicDisplaySnapshot
    PUBLIC PROPERTY Revision AS INT64 AUTO GET
    PUBLIC PROPERTY Mode AS BasicDisplayMode AUTO GET
    PUBLIC PROPERTY ActivePage AS INT AUTO GET
    PUBLIC PROPERTY VisiblePage AS INT AUTO GET
    PUBLIC PROPERTY Palette AS ImmutableArray<INT> AUTO GET
    PUBLIC PROPERTY AlternatePalette AS ImmutableArray<INT> AUTO GET
    PUBLIC PROPERTY Border AS INT AUTO GET
    PUBLIC PROPERTY BorderColor AS INT AUTO GET

    PROTECTED CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, palette AS ImmutableArray<INT>, alternatePalette AS ImmutableArray<INT>, border AS INT, borderColor AS INT)
        IF active < 0 .OR. active >= mode:PageCount .OR. visible < 0 .OR. visible >= mode:PageCount
            THROW ArgumentOutOfRangeException{"page"}
        ENDIF
        IF palette:IsDefaultOrEmpty .OR. palette:Length > 256 .OR. border < 0 .OR. border >= palette:Length .OR. alternatePalette:Length != palette:Length
            THROW ArgumentOutOfRangeException{"palette"}
        ENDIF
        SELF:Revision := revision
        SELF:Mode := mode
        ActivePage := active
        VisiblePage := visible
        SELF:Palette := palette
        SELF:AlternatePalette := alternatePalette
        SELF:Border := border
        SELF:BorderColor := borderColor
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicIndexedSnapshot INHERIT BasicDisplaySnapshot
    PUBLIC PROPERTY Pixels AS ImmutableArray<BYTE> AUTO GET
    PUBLIC PROPERTY CursorRow AS INT AUTO GET
    PUBLIC PROPERTY CursorColumn AS INT AUTO GET
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET
    PUBLIC PROPERTY CursorAttribute AS INT AUTO GET
    PUBLIC PROPERTY CursorBlinks AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, pixels AS BYTE[], palette AS INT[], border AS INT)
        SELF(revision,mode,active,visible,pixels,ImmutableArray.CreateRange<INT>(palette),ImmutableArray.CreateRange<INT>(palette),border,IIF(border >= 0 .AND. border < palette:Length,palette[border],0),0,0,FALSE,0,0,0)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, pixels AS BYTE[], palette AS ImmutableArray<INT>, alternatePalette AS ImmutableArray<INT>, border AS INT, borderColor AS INT, row AS INT, column AS INT, cursorVisible AS LOGIC, cursorStart AS INT, cursorEnd AS INT, cursorAttribute AS INT, cursorBlinks := TRUE AS LOGIC)
        SUPER(revision,mode,active,visible,palette,alternatePalette,border,borderColor)
        IF pixels:Length != mode:PixelWidth*mode:PixelHeight
            THROW ArgumentException{"Pixel data does not match the display dimensions."}
        ENDIF
        SELF:Pixels := ImmutableArray.CreateRange<BYTE>(pixels)
        FOREACH colorIndex AS BYTE IN SELF:Pixels
            IF colorIndex >= SELF:Palette:Length
                THROW ArgumentException{"Pixel index exceeds the palette."}
            ENDIF
        NEXT
        SELF:CursorRow := row
        SELF:CursorColumn := column
        SELF:CursorVisible := cursorVisible
        SELF:CursorStart := cursorStart
        SELF:CursorEnd := cursorEnd
        SELF:CursorAttribute := cursorAttribute
        SELF:CursorBlinks := cursorBlinks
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

    PUBLIC STATIC METHOD EgaColor(colorNumber AS INT) AS INT
        VAR red := IIF((colorNumber & 4) != 0,170,0)+IIF((colorNumber & 32) != 0,85,0)
        VAR green := IIF((colorNumber & 2) != 0,170,0)+IIF((colorNumber & 16) != 0,85,0)
        VAR blue := IIF((colorNumber & 1) != 0,170,0)+IIF((colorNumber & 8) != 0,85,0)
        RETURN -16777216+(red << 16)+(green << 8)+blue
    END METHOD

    PUBLIC STATIC METHOD MonoLevel(level AS INT) AS INT
        RETURN -16777216+IIF(level == 0,0,IIF(level == 1,0x00AA00,0x00FF00))
    END METHOD
END CLASS
