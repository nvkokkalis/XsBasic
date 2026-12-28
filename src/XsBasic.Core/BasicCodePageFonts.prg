USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.IO.Compression
USING System.Runtime.CompilerServices
NAMESPACE XsBasic.Core

// Compose each adapter's byte-indexed raster from the matching localized
// Oldschool Plus glyphs and a Unicode bitmap fallback. Font RAM continues
// to use the ordinary mode font, with no Unicode dependency during drawing.
INTERNAL SEALED CLASS BasicCodePageFonts
    PRIVATE STATIC INITONLY _cache := ConditionalWeakTable<BasicCodePage,BasicCodePageFonts>{} AS ConditionalWeakTable<BasicCodePage,BasicCodePageFonts>
    PRIVATE STATIC INITONLY _plusCga := Lazy<Dictionary<CHAR,INT[]>>{{ => LoadPlus("PlusCga8x8",8,8)}} AS Lazy<Dictionary<CHAR,INT[]>>
    PRIVATE STATIC INITONLY _plusEga := Lazy<Dictionary<CHAR,INT[]>>{{ => LoadPlus("PlusEga8x14",8,14)}} AS Lazy<Dictionary<CHAR,INT[]>>
    PRIVATE STATIC INITONLY _plusMda := Lazy<Dictionary<CHAR,INT[]>>{{ => LoadPlus("PlusMda9x14",9,14)}} AS Lazy<Dictionary<CHAR,INT[]>>
    PRIVATE STATIC INITONLY _unifont := Lazy<Dictionary<CHAR,BYTE[]>>{{ => LoadUnifont()}} AS Lazy<Dictionary<CHAR,BYTE[]>>

    INTERNAL PROPERTY Cga8x8 AS BasicBitmapFont AUTO GET
    INTERNAL PROPERTY Ega8x14 AS BasicBitmapFont AUTO GET
    INTERNAL PROPERTY Ega9x14 AS BasicBitmapFont AUTO GET
    INTERNAL PROPERTY Mda9x14 AS BasicBitmapFont AUTO GET

    PRIVATE CONSTRUCTOR(page AS BasicCodePage)
        IF page:Number == 437
            Cga8x8 := BasicBitmapFont.Cga8x8
            Ega8x14 := BasicBitmapFont.Ega8x14
            Ega9x14 := BasicBitmapFont.Ega9x14
            Mda9x14 := BasicBitmapFont.Mda9x14
        ELSE
            Cga8x8 := Compose(page,BasicBitmapFont.Cga8x8,_plusCga:Value)
            Ega8x14 := Compose(page,BasicBitmapFont.Ega8x14,_plusEga:Value)
            Ega9x14 := BasicBitmapFont.ExpandNine(Ega8x14)
            Mda9x14 := Compose(page,BasicBitmapFont.Mda9x14,_plusMda:Value)
        ENDIF
    END CONSTRUCTOR

    INTERNAL STATIC METHOD ForPage(page AS BasicCodePage) AS BasicCodePageFonts
        RETURN _cache:GetValue(page,{ selection => BasicCodePageFonts{selection} })
    END METHOD

    PRIVATE STATIC METHOD Compose(page AS BasicCodePage, original AS BasicBitmapFont, plus AS Dictionary<CHAR,INT[]>) AS BasicBitmapFont
        VAR masks := INT[]{256*original:Height}
        FOR VAR code := 0 UPTO 255
            VAR glyph := GlyphRows(page,(BYTE)code,original,plus)
            FOR VAR row := 0 UPTO original:Height-1
                VAR mask := glyph[row]
                IF original:Width == 9 .AND. code >= 128
                    // MDA's ninth dot follows the destination byte's range.
                    mask := (mask & ~1) | IIF(code >= 0xC0 .AND. code <= 0xDF,(mask >> 1) & 1,0)
                ENDIF
                masks[code*original:Height+row] := mask
            NEXT
        NEXT
        RETURN BasicBitmapFont{original:Width,original:Height,masks}
    END METHOD

    PRIVATE STATIC METHOD GlyphRows(page AS BasicCodePage, code AS BYTE, original AS BasicBitmapFont, plus AS Dictionary<CHAR,INT[]>) AS INT[]
        IF code < 128
            RETURN OriginalRows(original,code)
        ENDIF
        VAR character := page:GlyphCharacter(code)
        VAR inOriginal := BasicCodePage.Default:TryEncodeCharacter(character,OUT VAR originalCode)
        IF inOriginal .AND. character >= (CHAR)0x2500 .AND. character <= (CHAR)0x259F
            RETURN OriginalRows(original,originalCode)
        ENDIF
        IF plus:TryGetValue(character,OUT VAR rows)
            RETURN rows
        ENDIF
        IF inOriginal
            RETURN OriginalRows(original,originalCode)
        ENDIF
        IF !_unifont:Value:TryGetValue(character,OUT VAR glyph) .AND. !_unifont:Value:TryGetValue((CHAR)0xFFFD,OUT glyph)
            RETURN OriginalRows(original,(BYTE)'?')
        ENDIF
        RETURN ResizeGlyph(glyph,original:Width,original:Height)
    END METHOD

    PRIVATE STATIC METHOD OriginalRows(font AS BasicBitmapFont, code AS BYTE) AS INT[]
        VAR rows := INT[]{font:Height}
        FOR VAR row := 0 UPTO rows:Length-1
            rows[row] := font:RowMask(code,row)
        NEXT
        RETURN rows
    END METHOD

    PRIVATE STATIC METHOD ResizeGlyph(glyph AS BYTE[], width AS INT, height AS INT) AS INT[]
        VAR rows := INT[]{height}
        VAR wide := glyph:Length == 32
        FOR VAR row := 0 UPTO height-1
            VAR mask := 0
            // Merge source rows over each integer scanline band to retain
            // thin stems and diacritics at the smaller IBM raster sizes.
            FOR VAR sourceRow := row*16/height UPTO (row+1)*16/height-1
                IF wide
                    VAR sourceMask := ((INT)glyph[sourceRow*2] << 8) | glyph[sourceRow*2+1]
                    FOR VAR column := 0 UPTO 7
                        IF (sourceMask & (3 << (14-column*2))) != 0
                            mask := mask | (1 << (7-column))
                        ENDIF
                    NEXT
                ELSE
                    mask := mask | glyph[sourceRow]
                ENDIF
            NEXT
            rows[row] := IIF(width == 9,mask << 1,mask)
        NEXT
        RETURN rows
    END METHOD

    PRIVATE STATIC METHOD LoadPlus(name AS STRING, width AS INT, height AS INT) AS Dictionary<CHAR,INT[]>
        USING VAR resource := OpenFont(name)
        USING VAR reader := BinaryReader{resource}
        VAR result := Dictionary<CHAR,INT[]>{}
        DO WHILE resource:Position < resource:Length
            VAR character := (CHAR)reader:ReadUInt16()
            VAR rows := INT[]{height}
            FOR VAR row := 0 UPTO height-1
                rows[row] := IIF(width <= 8,(INT)reader:ReadByte(),(INT)reader:ReadUInt16())
            NEXT
            result:Add(character,rows)
        ENDDO
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD LoadUnifont() AS Dictionary<CHAR,BYTE[]>
        USING VAR resource := OpenFont("Unifont")
        USING VAR compressed := GZipStream{resource,CompressionMode.Decompress}
        USING VAR reader := StreamReader{compressed}
        VAR result := Dictionary<CHAR,BYTE[]>{}
        DO WHILE TRUE
            VAR line := reader:ReadLine()
            IF line == NULL
                EXIT
            ENDIF
            IF line:Length != 37 .AND. line:Length != 69
                LOOP
            ENDIF
            IF line[4] != ':' .OR. !UInt16.TryParse(line:Substring(0,4),NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,OUT VAR value)
                LOOP
            ENDIF
            result:Add((CHAR)value,Convert.FromHexString(line:Substring(5)))
        ENDDO
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD OpenFont(name AS STRING) AS Stream
        VAR resource := typeof(BasicCodePageFonts):Assembly:GetManifestResourceStream("XsBasic.Core.Fonts."+name)
        IF resource == NULL
            THROW InvalidOperationException{"Missing international bitmap font "+name}
        ENDIF
        RETURN resource
    END METHOD
END CLASS
