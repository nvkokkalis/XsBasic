USING System
NAMESPACE XsBasic.Core

// Tile strings describe packed CGA pixels or eight-pixel EGA bit planes.
// Decode once so PAINT uses the same logical indices as the other operations.
INTERNAL SEALED CLASS BasicPaintPattern
    PRIVATE INITONLY _colors AS BYTE[]
    PUBLIC PROPERTY Width AS INT AUTO GET
    PUBLIC PROPERTY Height AS INT AUTO GET

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode, definition AS STRING, codePage := NULL AS BasicCodePage?)
        VAR bytes := (codePage ?? BasicCodePage.Default):Encode(definition)
        IF bytes:Length == 0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR packing := BasicPixelPacking{mode}
        Width := IIF(packing:Planar,8,8/packing:BitsPerPixel)
        VAR rowSize := packing:RowSize(Width)
        Height := (bytes:Length+rowSize-1)/rowSize
        VAR padded := BYTE[]{Height*rowSize}
        Array.Copy(bytes,padded,bytes:Length)
        _colors := BYTE[]{Width*Height}
        FOR VAR row := 0 UPTO Height-1
            FOR VAR column := 0 UPTO Width-1
                _colors[row*Width+column] := (BYTE)packing:ReadPixel(padded,row*rowSize,1,column)
            NEXT
        NEXT
    END CONSTRUCTOR

    PUBLIC METHOD ColorAt(x AS INT, y AS INT) AS BYTE
        RETURN _colors[(y%Height)*Width+x%Width]
    END METHOD

    PUBLIC METHOD MatchesBackgroundRow(y AS INT, background AS BasicPaintPattern) AS LOGIC
        FOR VAR column := 0 UPTO Width-1
            IF ColorAt(column,y) != background:ColorAt(column,0)
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    PUBLIC METHOD ValidateBackground(background AS BasicPaintPattern) AS VOID
        // The repeated tile must differ from the background and cannot have
        // three consecutive matching rows, including across tile boundaries.
        VAR matching := 0
        VAR consecutive := 0
        FOR VAR row := 0 UPTO Height+1
            IF MatchesBackgroundRow(row,background)
                IF row < Height
                    matching++
                ENDIF
                consecutive++
                IF consecutive > 2
                    THROW BasicRuntimeException{5}
                ENDIF
            ELSE
                consecutive := 0
            ENDIF
        NEXT
        IF matching == Height
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD
END CLASS
