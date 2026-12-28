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
            THROW ArgumentException{"A code-page font requires 256 complete glyphs."}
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

    INTERNAL METHOD FindGlyph(masks AS INT[]) AS BYTE
        // Start at space, then test the remaining byte-indexed glyphs.
        FOR VAR index := 0 UPTO 255
            VAR code := (index+32)%256
            VAR matches := TRUE
            FOR VAR scanline := 0 UPTO Height-1
                IF masks[scanline] != _masks[code*Height+scanline]
                    matches := FALSE
                    EXIT
                ENDIF
            NEXT
            IF matches
                RETURN (BYTE)code
            ENDIF
        NEXT
        RETURN (BYTE)0
    END METHOD

    PUBLIC STATIC PROPERTY Ega8x14 AS BasicBitmapFont AUTO GET := Load("XsBasic.Core.Fonts.Ega8x14",8,14)
    PUBLIC STATIC PROPERTY Cga8x8 AS BasicBitmapFont AUTO GET := Load("XsBasic.Core.Fonts.Cga8x8",8,8)
    PUBLIC STATIC PROPERTY Mda9x14 AS BasicBitmapFont AUTO GET := Load("XsBasic.Core.Fonts.Mda9x14",9,14)
    PUBLIC STATIC PROPERTY Ega9x14 AS BasicBitmapFont AUTO GET := ExpandNine(Ega8x14)

    PRIVATE STATIC METHOD Load(resourceName AS STRING, width AS INT, height AS INT) AS BasicBitmapFont
        USING VAR resource := typeof(BasicBitmapFont):Assembly:GetManifestResourceStream(resourceName)
        IF resource == NULL
            THROW InvalidOperationException{"The bitmap font resource is missing: "+resourceName}
        ENDIF
        VAR masks := INT[]{256*height}
        USING VAR reader := BinaryReader{resource}
        FOR VAR index := 0 UPTO masks:Length-1
            IF width <= 8
                masks[index] := reader:ReadByte()
            ELSE
                masks[index] := reader:ReadUInt16()
            ENDIF
        NEXT
        IF resource:ReadByte() != -1
            THROW InvalidOperationException{"Invalid bitmap font length."}
        ENDIF
        RETURN BasicBitmapFont{width,height,masks}
    END METHOD

    INTERNAL STATIC METHOD ExpandNine(font AS BasicBitmapFont) AS BasicBitmapFont
        VAR masks := INT[]{256*font:Height}
        FOR VAR code := 0 UPTO 255
            FOR VAR scanline := 0 UPTO font:Height-1
                VAR mask := font:RowMask((BYTE)code,scanline)
                // In nine-dot text mode, the line-graphics range repeats the eighth dot.
                masks[code*font:Height+scanline] := (mask << 1) | IIF(code >= 0xC0 .AND. code <= 0xDF,mask & 1,0)
            NEXT
        NEXT
        RETURN BasicBitmapFont{9,font:Height,masks}
    END METHOD
END CLASS
