USING System
NAMESPACE XsBasic.Core

// Produces a native-size ARGB raster using only data in an immutable snapshot.
PUBLIC STATIC CLASS BasicFrameRenderer
    PUBLIC STATIC METHOD RenderInto(snapshot AS BasicDisplaySnapshot, pixels AS INT[], textBlinkVisible AS LOGIC, cursorBlinkVisible AS LOGIC) AS VOID
        IF pixels:Length != snapshot:Mode:PixelWidth*snapshot:Mode:PixelHeight
            THROW ArgumentException{"The output buffer does not match the display dimensions."}
        ENDIF
        IF snapshot IS BasicTextSnapshot
            RenderText((BasicTextSnapshot)snapshot,pixels,textBlinkVisible,cursorBlinkVisible)
        ELSEIF snapshot IS BasicIndexedSnapshot
            VAR frame := (BasicIndexedSnapshot)snapshot
            RenderIndexed(frame,pixels,textBlinkVisible,cursorBlinkVisible)
        ELSE
            THROW ArgumentException{"Unsupported display snapshot."}
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD RenderIndexed(frame AS BasicIndexedSnapshot, pixels AS INT[], textBlinkVisible AS LOGIC, cursorBlinkVisible AS LOGIC) AS VOID
        VAR palette := IIF(textBlinkVisible,frame:Palette,frame:AlternatePalette)
        FOR VAR index := 0 UPTO pixels:Length-1
            pixels[index] := palette[frame:Pixels[index]]
        NEXT
        IF !frame:CursorVisible .OR. (frame:CursorBlinks .AND. !cursorBlinkVisible)
            RETURN
        ENDIF
        VAR mode := frame:Mode
        VAR x := frame:CursorColumn*mode:CellWidth
        VAR y := frame:CursorRow*mode:CellHeight
        FOR VAR scanline := frame:CursorStart UPTO frame:CursorEnd
            VAR offset := (y+scanline)*mode:PixelWidth+x
            FOR VAR column := 0 UPTO mode:CellWidth-1
                // Graphics cursor inversion is presentation-only.
                pixels[offset+column] := palette[(INT)frame:Pixels[offset+column] ~ frame:CursorAttribute]
            NEXT
        NEXT
    END METHOD

    PRIVATE STATIC METHOD RenderText(frame AS BasicTextSnapshot, pixels AS INT[], textBlinkVisible AS LOGIC, cursorBlinkVisible AS LOGIC) AS VOID
        VAR cellWidth := frame:Mode:CellWidth
        VAR cellHeight := frame:Mode:CellHeight
        VAR pixelWidth := frame:Mode:PixelWidth
        VAR fullMask := (1 << cellWidth)-1
        VAR cursorStart := Math.Clamp(frame:CursorStart,0,cellHeight-1)
        VAR cursorEnd := Math.Clamp(frame:CursorEnd,0,cellHeight-1)
        FOR VAR row := 0 UPTO frame:Rows-1
            FOR VAR column := 0 UPTO frame:Columns-1
                VAR cellIndex := row*frame:Columns+column
                VAR attribute := frame:Attributes[cellIndex]
                VAR font := frame:FontForAttribute(attribute)
                VAR foreground := frame:ForegroundColor(attribute)
                VAR background := frame:BackgroundColor(attribute)
                VAR glyphVisible := textBlinkVisible .OR. !frame:Blinks(attribute)
                VAR cursorHere := cursorBlinkVisible .AND. frame:CursorVisible .AND. row == frame:CursorRow .AND. column == frame:CursorColumn
                FOR VAR scanline := 0 UPTO cellHeight-1
                    VAR mask := IIF(glyphVisible,font:RowMask(frame:Characters[cellIndex],scanline),0)
                    IF glyphVisible .AND. frame:Underlines(attribute) .AND. scanline == cellHeight-1
                        mask := fullMask
                    ENDIF
                    IF cursorHere .AND. IsCursorScanline(scanline,cursorStart,cursorEnd)
                        mask := fullMask
                    ENDIF
                    VAR offset := (row*cellHeight+scanline)*pixelWidth+column*cellWidth
                    FOR VAR glyphColumn := 0 UPTO cellWidth-1
                        VAR bitMask := 1 << (cellWidth-1-glyphColumn)
                        pixels[offset+glyphColumn] := IIF((mask & bitMask) != 0,foreground,background)
                    NEXT
                NEXT
            NEXT
        NEXT
    END METHOD

    PRIVATE STATIC METHOD IsCursorScanline(scanline AS INT, first AS INT, last AS INT) AS LOGIC
        IF first <= last
            RETURN scanline >= first .AND. scanline <= last
        ENDIF
        // The EGA cursor can span the bottom and top of the character cell.
        RETURN scanline >= first .OR. scanline <= last
    END METHOD
END CLASS
