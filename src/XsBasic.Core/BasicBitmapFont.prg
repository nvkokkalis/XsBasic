USING System
USING System.Collections.Immutable
USING System.IO
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicBitmapFont
    PUBLIC PROPERTY Width AS INT AUTO GET
    PUBLIC PROPERTY Height AS INT AUTO GET
    PRIVATE INITONLY _masks AS ImmutableArray<INT>

    PUBLIC CONSTRUCTOR(width AS INT, height AS INT, masks AS INT[])
        IF width < 1 .OR. width > 16 .OR. height < 1 .OR. height > 32
            THROW ArgumentOutOfRangeException{"glyph dimensions"}
        ENDIF
        IF masks:Length != 256*height
            THROW ArgumentException{"A CP437 font requires 256 complete glyphs."}
        ENDIF
        VAR maximum := (1 << width)-1
        FOREACH mask AS INT IN masks
            IF mask < 0 .OR. mask > maximum
                THROW ArgumentException{"A glyph row exceeds its width."}
            ENDIF
        NEXT
        SELF:Width := width
        SELF:Height := height
        _masks := ImmutableArray.CreateRange<INT>(masks)
    END CONSTRUCTOR

    PUBLIC METHOD RowMask(character AS BYTE, scanline AS INT) AS INT
        IF scanline < 0 .OR. scanline >= Height
            THROW ArgumentOutOfRangeException{"scanline"}
        ENDIF
        RETURN _masks[(INT)character*Height+scanline]
    END METHOD

    PUBLIC STATIC PROPERTY Ega8x14 AS BasicBitmapFont AUTO GET := LoadEga()

    PRIVATE STATIC METHOD LoadEga() AS BasicBitmapFont
        USING VAR resource := typeof(BasicBitmapFont):Assembly:GetManifestResourceStream("XsBasic.Core.Fonts.Ega8x14")
        IF resource == NULL
            THROW InvalidOperationException{"The EGA bitmap font resource is missing."}
        ENDIF
        VAR bytes := BYTE[]{256*14}
        resource:ReadExactly(bytes)
        IF resource:ReadByte() != -1
            THROW InvalidOperationException{"Invalid EGA bitmap font length."}
        ENDIF
        VAR masks := INT[]{bytes:Length}
        FOR VAR index := 0 UPTO bytes:Length-1
            masks[index] := bytes[index]
        NEXT
        RETURN BasicBitmapFont{8,14,masks}
    END METHOD
END CLASS
