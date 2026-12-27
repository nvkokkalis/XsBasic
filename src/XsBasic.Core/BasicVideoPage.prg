USING System
NAMESPACE XsBasic.Core

// BASIC pages are views of adapter memory and own only editor metadata.
INTERNAL SEALED CLASS BasicVideoPage
    PRIVATE INITONLY _mode AS BasicDisplayMode
    PRIVATE INITONLY _memory AS BasicVideoMemory
    PRIVATE INITONLY _pageNumber AS INT
    PUBLIC PROPERTY Lengths AS INT[] AUTO GET := INT[]{25}
    PUBLIC PROPERTY Terminators AS BasicLineTerminator[] AUTO GET := BasicLineTerminator[]{25}
    PUBLIC PROPERTY Row AS INT AUTO GET SET := 1
    PUBLIC PROPERTY Column AS INT AUTO GET SET

    PUBLIC CONSTRUCTOR(memory AS BasicVideoMemory, mode AS BasicDisplayMode, pageNumber AS INT, attribute AS BYTE)
        _memory := memory
        _mode := mode
        _pageNumber := pageNumber
        _memory:ClearPage(pageNumber,attribute)
    END CONSTRUCTOR

    PUBLIC METHOD ReadPixel(x AS INT, y AS INT) AS BYTE
        RETURN _memory:ReadPixel(_pageNumber,x,y)
    END METHOD

    PUBLIC METHOD WritePixel(x AS INT, y AS INT, attribute AS BYTE) AS VOID
        _memory:WritePixel(_pageNumber,x,y,attribute)
    END METHOD

    PUBLIC METHOD FillSpan(y AS INT, first AS INT, count AS INT, attribute AS BYTE) AS VOID
        _memory:FillSpan(_pageNumber,y,first,count,attribute)
    END METHOD

    PUBLIC METHOD CapturePixels() AS BYTE[]
        RETURN _memory:CapturePixels(_pageNumber)
    END METHOD

    PUBLIC METHOD CaptureText(characters OUT BYTE[], attributes OUT BYTE[]) AS VOID
        VAR cellCount := _mode:Columns*_mode:Rows
        characters := BYTE[]{cellCount}
        attributes := BYTE[]{cellCount}
        FOR VAR index := 0 UPTO cellCount-1
            _memory:ReadCell(_pageNumber,index,OUT VAR character,OUT VAR attribute)
            characters[index] := character
            attributes[index] := attribute
        NEXT
    END METHOD

    PUBLIC METHOD WriteCell(index AS INT, character AS BYTE, attribute AS BYTE) AS VOID
        IF !_mode:IsGraphics
            _memory:WriteCell(_pageNumber,index,character,attribute)
            RETURN
        ENDIF
        VAR x := (index % _mode:Columns)*_mode:CellWidth
        VAR y := (index / _mode:Columns)*_mode:CellHeight
        VAR foreground := (BYTE)((INT)attribute & 15)
        VAR background := (BYTE)((INT)attribute >> 4)
        FOR VAR scanline := 0 UPTO _mode:CellHeight-1
            VAR mask := _mode:Font:RowMask(character,scanline)
            FOR VAR column := 0 UPTO _mode:CellWidth-1
                WritePixel(x+column,y+scanline,IIF((mask & (1 << (_mode:CellWidth-1-column))) != 0,foreground,background))
            NEXT
        NEXT
    END METHOD

    PUBLIC METHOD ReadCell(index AS INT, character OUT BYTE, attribute OUT BYTE) AS VOID
        IF !_mode:IsGraphics
            _memory:ReadCell(_pageNumber,index,OUT character,OUT attribute)
            RETURN
        ENDIF
        VAR x := (index % _mode:Columns)*_mode:CellWidth
        VAR y := (index / _mode:Columns)*_mode:CellHeight
        VAR masks := INT[]{_mode:CellHeight}
        VAR foreground := (BYTE)0
        FOR VAR scanline := 0 UPTO _mode:CellHeight-1
            VAR mask := 0
            FOR VAR column := 0 UPTO _mode:CellWidth-1
                VAR colorIndex := ReadPixel(x+column,y+scanline)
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
            FOR VAR row := (first-1)*_mode:CellHeight UPTO last*_mode:CellHeight-1
                FillSpan(row,0,_mode:PixelWidth,0)
            NEXT
        ELSE
            VAR start := (first-1)*_mode:Columns
            VAR count := (last-first+1)*_mode:Columns
            FOR VAR index := start UPTO start+count-1
                WriteCell(index,32,attribute)
            NEXT
        ENDIF
        ResetLogicalRows(first,last)
    END METHOD

    PUBLIC METHOD ResetLogicalRows(first AS INT, last AS INT) AS VOID
        Array.Clear(Lengths,first-1,last-first+1)
        Array.Fill(Terminators,BasicLineTerminator.EndOfLine,first-1,last-first+1)
    END METHOD

    PUBLIC METHOD CopyRows(source AS INT, destination AS INT, count AS INT) AS VOID
        VAR stepSize := IIF(destination > source,-1,1)
        VAR position := IIF(stepSize < 0,count-1,0)
        FOR VAR copied := 0 UPTO count-1
            VAR fromRow := source-1+position
            VAR toRow := destination-1+position
            IF _mode:IsGraphics
                FOR VAR scanline := 0 UPTO _mode:CellHeight-1
                    _memory:CopyScanline(_pageNumber,fromRow*_mode:CellHeight+scanline,toRow*_mode:CellHeight+scanline)
                NEXT
            ELSE
                FOR VAR column := 0 UPTO _mode:Columns-1
                    _memory:ReadCell(_pageNumber,fromRow*_mode:Columns+column,OUT VAR character,OUT VAR attribute)
                    _memory:WriteCell(_pageNumber,toRow*_mode:Columns+column,character,attribute)
                NEXT
            ENDIF
            position += stepSize
        NEXT
        Array.Copy(Lengths,source-1,Lengths,destination-1,count)
        Array.Copy(Terminators,source-1,Terminators,destination-1,count)
    END METHOD

    PUBLIC METHOD CopyContents(source AS BasicVideoPage) AS VOID
        _memory:CopyPage(source:_pageNumber,_pageNumber)
        Array.Copy(source:Lengths,Lengths,Lengths:Length)
        Array.Copy(source:Terminators,Terminators,Terminators:Length)
    END METHOD
END CLASS
