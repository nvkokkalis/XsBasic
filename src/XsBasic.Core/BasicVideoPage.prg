USING System
NAMESPACE XsBasic.Core

// Text pages store character/attribute bytes. Graphics pages store only the
// actual pixel indices, while both retain the screen editor's line metadata.
INTERNAL SEALED CLASS BasicVideoPage
    PRIVATE INITONLY _mode AS BasicDisplayMode
    PUBLIC PROPERTY Cells AS BYTE[] AUTO GET
    PUBLIC PROPERTY Attributes AS BYTE[] AUTO GET
    PUBLIC PROPERTY Pixels AS BYTE[] AUTO GET
    PUBLIC PROPERTY Lengths AS INT[] AUTO GET := INT[]{25}
    PUBLIC PROPERTY Terminators AS BasicLineTerminator[] AUTO GET := BasicLineTerminator[]{25}
    PUBLIC PROPERTY Row AS INT AUTO GET SET := 1
    PUBLIC PROPERTY Column AS INT AUTO GET SET

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode, attribute AS BYTE)
        _mode := mode
        VAR cellCount := IIF(mode:IsGraphics,0,mode:Columns*mode:Rows)
        Cells := BYTE[]{cellCount}
        Attributes := BYTE[]{cellCount}
        Pixels := BYTE[]{IIF(mode:IsGraphics,mode:PixelWidth*mode:PixelHeight,0)}
        Array.Fill(Cells,(BYTE)32)
        Array.Fill(Attributes,attribute)
    END CONSTRUCTOR

    PUBLIC METHOD WriteCell(index AS INT, character AS BYTE, attribute AS BYTE) AS VOID
        IF !_mode:IsGraphics
            Cells[index] := character
            Attributes[index] := attribute
            RETURN
        ENDIF
        VAR x := (index % _mode:Columns)*_mode:CellWidth
        VAR y := (index / _mode:Columns)*_mode:CellHeight
        VAR foreground := (BYTE)((INT)attribute & 15)
        VAR background := (BYTE)((INT)attribute >> 4)
        FOR VAR scanline := 0 UPTO _mode:CellHeight-1
            VAR mask := _mode:Font:RowMask(character,scanline)
            VAR offset := (y+scanline)*_mode:PixelWidth+x
            FOR VAR column := 0 UPTO _mode:CellWidth-1
                Pixels[offset+column] := IIF((mask & (1 << (_mode:CellWidth-1-column))) != 0,foreground,background)
            NEXT
        NEXT
    END METHOD

    PUBLIC METHOD ReadCell(index AS INT, character OUT BYTE, attribute OUT BYTE) AS VOID
        IF !_mode:IsGraphics
            character := Cells[index]
            attribute := Attributes[index]
            RETURN
        ENDIF
        VAR x := (index % _mode:Columns)*_mode:CellWidth
        VAR y := (index / _mode:Columns)*_mode:CellHeight
        VAR masks := INT[]{_mode:CellHeight}
        VAR foreground := (BYTE)0
        FOR VAR scanline := 0 UPTO _mode:CellHeight-1
            VAR offset := (y+scanline)*_mode:PixelWidth+x
            VAR mask := 0
            FOR VAR column := 0 UPTO _mode:CellWidth-1
                VAR colorIndex := Pixels[offset+column]
                mask <<= 1
                IF colorIndex != 0
                    mask |= 1
                    foreground := colorIndex
                ENDIF
            NEXT
            masks[scanline] := mask
        NEXT
        // Graphics BIOS character reads compare glyph masks. Prefer printable
        // codes for shared glyphs, such as the several blank CP437 characters.
        attribute := foreground
        character := _mode:Font:FindGlyph(masks)
    END METHOD

    PUBLIC METHOD BlankRows(first AS INT, last AS INT, attribute AS BYTE) AS VOID
        IF _mode:IsGraphics
            VAR stride := _mode:PixelWidth*_mode:CellHeight
            Array.Clear(Pixels,(first-1)*stride,(last-first+1)*stride)
        ELSE
            VAR start := (first-1)*_mode:Columns
            VAR count := (last-first+1)*_mode:Columns
            Array.Fill(Cells,(BYTE)32,start,count)
            Array.Fill(Attributes,attribute,start,count)
        ENDIF
        ResetLogicalRows(first,last)
    END METHOD

    PUBLIC METHOD ResetLogicalRows(first AS INT, last AS INT) AS VOID
        Array.Clear(Lengths,first-1,last-first+1)
        Array.Fill(Terminators,BasicLineTerminator.EndOfLine,first-1,last-first+1)
    END METHOD

    PUBLIC METHOD CopyRows(source AS INT, destination AS INT, count AS INT) AS VOID
        IF _mode:IsGraphics
            VAR stride := _mode:PixelWidth*_mode:CellHeight
            Array.Copy(Pixels,(source-1)*stride,Pixels,(destination-1)*stride,count*stride)
        ELSE
            Array.Copy(Cells,(source-1)*_mode:Columns,Cells,(destination-1)*_mode:Columns,count*_mode:Columns)
            Array.Copy(Attributes,(source-1)*_mode:Columns,Attributes,(destination-1)*_mode:Columns,count*_mode:Columns)
        ENDIF
        Array.Copy(Lengths,source-1,Lengths,destination-1,count)
        Array.Copy(Terminators,source-1,Terminators,destination-1,count)
    END METHOD

    PUBLIC METHOD CopyContents(source AS BasicVideoPage) AS VOID
        Array.Copy(source:Pixels,Pixels,Pixels:Length)
        Array.Copy(source:Cells,Cells,Cells:Length)
        Array.Copy(source:Attributes,Attributes,Attributes:Length)
        Array.Copy(source:Lengths,Lengths,Lengths:Length)
        Array.Copy(source:Terminators,Terminators,Terminators:Length)
    END METHOD
END CLASS
