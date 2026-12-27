USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicTextSnapshot INHERIT BasicDisplaySnapshot
    PUBLIC PROPERTY Columns AS INT => Mode:Columns
    PUBLIC PROPERTY Rows AS INT => Mode:Rows
    PUBLIC PROPERTY Characters AS ImmutableArray<BYTE> AUTO GET
    PUBLIC PROPERTY Attributes AS ImmutableArray<BYTE> AUTO GET
    PUBLIC PROPERTY Font AS BasicBitmapFont AUTO GET
    PUBLIC PROPERTY AlternateFont AS BasicBitmapFont AUTO GET
    PUBLIC PROPERTY BlinkEnabled AS LOGIC AUTO GET
    PUBLIC PROPERTY CursorRow AS INT AUTO GET
    PUBLIC PROPERTY CursorColumn AS INT AUTO GET
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET
    INTERNAL CONSTRUCTOR(revision AS INT64, mode AS BasicDisplayMode, active AS INT, visible AS INT, characters AS BYTE[], attributes AS BYTE[], row AS INT, column AS INT, cursorVisible AS LOGIC, cursorStart AS INT, cursorEnd AS INT, palette AS ImmutableArray<INT>, border AS INT, borderColor AS INT, font := NULL AS BasicBitmapFont?, alternateFont := NULL AS BasicBitmapFont?, blinkEnabled := TRUE AS LOGIC)
        SUPER(revision,mode,active,visible,palette,palette,border,borderColor)
        SELF:Characters := ImmutableArray.CreateRange<BYTE>(characters)
        SELF:Attributes := ImmutableArray.CreateRange<BYTE>(attributes)
        SELF:Font := font ?? mode:Font
        SELF:AlternateFont := alternateFont ?? SELF:Font
        SELF:BlinkEnabled := blinkEnabled
        SELF:CursorRow := row
        SELF:CursorColumn := column
        SELF:CursorVisible := cursorVisible
        SELF:CursorStart := cursorStart
        SELF:CursorEnd := cursorEnd
    END CONSTRUCTOR

    PUBLIC METHOD ForegroundColor(attribute AS BYTE) AS INT
        IF !Object.ReferenceEquals(Font,AlternateFont)
            attribute := (BYTE)((INT)attribute & ~8)
        ENDIF
        IF Mode:Profile:IsMonochrome
            SWITCH (INT)attribute & 127
            CASE 0
            CASE 8
            CASE 0x70
                RETURN Palette[0]
            CASE 0x78
                RETURN -16777216+0x005500
            END SWITCH
            VAR foreground := (INT)attribute & 15
            RETURN Palette[IIF(foreground == 0,7,IIF(foreground == 8,15,foreground))]
        ENDIF
        RETURN Palette[(INT)attribute & 15]
    END METHOD

    PUBLIC METHOD BackgroundColor(attribute AS BYTE) AS INT
        IF Mode:Profile:IsMonochrome
            RETURN Palette[IIF(((INT)attribute & 119) == 0x70,7,0)]
        ENDIF
        RETURN Palette[((INT)attribute >> 4) & IIF(BlinkEnabled,7,15)]
    END METHOD

    PUBLIC METHOD Underlines(attribute AS BYTE) AS LOGIC
        RETURN Mode:Profile:IsMonochrome .AND. ((INT)attribute & 7) == 1
    END METHOD

    PUBLIC METHOD Blinks(attribute AS BYTE) AS LOGIC
        RETURN BlinkEnabled .AND. ((INT)attribute & 128) != 0
    END METHOD

    PUBLIC METHOD FontForAttribute(attribute AS BYTE) AS BasicBitmapFont
        RETURN IIF(((INT)attribute & 8) != 0,AlternateFont,Font)
    END METHOD
END CLASS
