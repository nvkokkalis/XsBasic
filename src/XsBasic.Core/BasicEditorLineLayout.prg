USING System
USING System.Collections.Generic
USING System.Text
NAMESPACE XsBasic.Core

// Logical LF occupies a terminator cell and advances to the following
// physical row. The console host needs cell positions for the same byte
// offsets that the native screen editor uses when reflowing a line.
PUBLIC SEALED CLASS BasicEditorLineLayout
    PRIVATE INITONLY _rows AS List<BasicLineLayoutRow>
    PRIVATE INITONLY _positions AS INT[]
    PUBLIC PROPERTY Width AS INT AUTO GET
    PUBLIC PROPERTY FirstColumn AS INT AUTO GET
    PUBLIC PROPERTY DisplayCells AS STRING AUTO GET
    PUBLIC PROPERTY RowCount AS INT => _rows:Count

    PUBLIC CONSTRUCTOR(text AS STRING, width AS INT, firstColumn AS INT, codePage := NULL AS BasicCodePage?)
        IF width < 1 .OR. firstColumn < 0 .OR. firstColumn >= width
            THROW ArgumentOutOfRangeException{"width"}
        ENDIF
        SELF:Width := width
        SELF:FirstColumn := firstColumn
        VAR page := codePage ?? BasicCodePage.Default
        VAR bytes := page:Encode(text)
        _rows := BuildRows(bytes,width,firstColumn)
        _positions := INT[]{bytes:Length+1}
        VAR cells := StringBuilder{}
        FOREACH row AS BasicLineLayoutRow IN _rows
            FOR VAR index := 0 UPTO row:Count-1
                _positions[row:Offset+index] := cells:Length
                VAR character := bytes[row:Offset+index]
                // A stored control byte is a single editor cell. Avoid
                // issuing a second host control operation while redrawing.
                cells:Append(IIF(character < 32,' ',page:GlyphCharacter(character)))
            NEXT
            IF row:Terminator == BasicLineTerminator.LineFeed
                _positions[row:Offset+row:Count] := cells:Length
                cells:Append(' ',width-(firstColumn+cells:Length)%width)
            ENDIF
        NEXT
        _positions[bytes:Length] := cells:Length
        DisplayCells := cells:ToString()
    END CONSTRUCTOR

    PUBLIC METHOD CellOffset(offset AS INT) AS INT
        RETURN _positions[Math.Clamp(offset,0,_positions:Length-1)]
    END METHOD

    PUBLIC METHOD ColumnAt(offset AS INT) AS INT
        RETURN (FirstColumn+CellOffset(offset))%Width
    END METHOD

    PUBLIC METHOD OffsetAtCell(cell AS INT) AS INT
        // Blanks between an LF terminator and the following row map to
        // the LF byte. Wrapped rows have no additional logical byte.
        VAR offset := Array.BinarySearch<INT>(_positions,cell)
        RETURN IIF(offset >= 0,offset,Math.Clamp((~offset)-1,0,_positions:Length-1))
    END METHOD

    PUBLIC METHOD PhysicalEnd(offset AS INT) AS INT
        offset := Math.Clamp(offset,0,_positions:Length-1)
        FOREACH row AS BasicLineLayoutRow IN _rows
            VAR finish := row:Offset+row:Count
            IF offset < finish .OR. (offset == finish .AND. row:Terminator != BasicLineTerminator.Wrap)
                RETURN finish
            ENDIF
        NEXT
        RETURN _positions:Length-1
    END METHOD

    INTERNAL STATIC METHOD BuildRows(bytes AS IReadOnlyList<BYTE>, width AS INT, firstColumn AS INT) AS List<BasicLineLayoutRow>
        VAR rows := List<BasicLineLayoutRow>{}
        VAR offset := 0
        VAR capacity := width-firstColumn
        DO WHILE TRUE
            VAR first := offset
            DO WHILE offset < bytes:Count .AND. offset-first < capacity .AND. bytes[offset] != 10
                offset++
            ENDDO
            VAR length := offset-first
            IF offset == bytes:Count
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.EndOfLine})
                RETURN rows
            ENDIF
            IF length < capacity .AND. bytes[offset] == 10
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.LineFeed})
                offset++
            ELSE
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.Wrap})
            ENDIF
            capacity := width
        ENDDO
    END METHOD
END CLASS
