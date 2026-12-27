USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    PUBLIC PROPERTY EditorAttribute AS BYTE => AttributeByte

    PUBLIC METHOD SetInsertMode(active AS LOGIC) AS VOID
        IF _insertMode != active
            _insertMode := active
            Revision++
        ENDIF
    END METHOD

    // SCNDRV's terminator table distinguishes continuation rows from hard
    // line endings and explicit line feeds. All reads use the active page.
    PUBLIC METHOD ReadLogicalLine() AS BasicLogicalLine
        VAR first := _row
        DO WHILE first > TopRow .AND. CurrentPage:Terminators[first-2] != BasicLineTerminator.EndOfLine
            first--
        ENDDO
        VAR logicalLine := BasicLogicalLine{first}
        FOR VAR row := first UPTO BottomRow
            VAR length := CurrentPage:Lengths[row-1]
            VAR terminator := CurrentPage:Terminators[row-1]
            IF terminator == BasicLineTerminator.Wrap
                length := Width
            ENDIF
            IF row == _row
                logicalLine:CursorOffset := logicalLine:Bytes:Count+IIF(terminator == BasicLineTerminator.LineFeed,Math.Min(_column,length),_column)
                logicalLine:PhysicalEndOffset := logicalLine:Bytes:Count+length
            ENDIF
            VAR start := (row-1)*Width
            FOR VAR column := 0 UPTO length-1
                CurrentPage:ReadCell(start+column,OUT VAR character,OUT VAR colorAttribute)
                logicalLine:Bytes:Add(character)
                logicalLine:Attributes:Add(IIF(_mode:IsGraphics .AND. character == 32,AttributeByte,colorAttribute))
            NEXT
            logicalLine:LastRow := row
            IF terminator == BasicLineTerminator.EndOfLine .OR. row == BottomRow
                EXIT
            ENDIF
            IF terminator == BasicLineTerminator.LineFeed
                logicalLine:Bytes:Add(10)
                logicalLine:Attributes:Add(AttributeByte)
            ENDIF
        NEXT
        RETURN logicalLine
    END METHOD

    PRIVATE METHOD Layout(logicalLine AS BasicLogicalLine) AS List<BasicLineLayoutRow>
        VAR rows := List<BasicLineLayoutRow>{}
        VAR offset := 0
        DO WHILE TRUE
            VAR first := offset
            DO WHILE offset < logicalLine:Bytes:Count .AND. offset-first < Width .AND. logicalLine:Bytes[offset] != 10
                offset++
            ENDDO
            VAR length := offset-first
            IF offset == logicalLine:Bytes:Count
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.EndOfLine})
                EXIT
            ENDIF
            IF length < Width .AND. logicalLine:Bytes[offset] == 10
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.LineFeed})
                offset++
            ELSE
                rows:Add(BasicLineLayoutRow{first,length,BasicLineTerminator.Wrap})
            ENDIF
        ENDDO
        RETURN rows
    END METHOD

    // Reflow only the edited logical line, moving the following physical
    // rows within the scrolling region when the line grows or shrinks.
    PUBLIC METHOD ReplaceLogicalLine(logicalLine AS BasicLogicalLine, cursorOffset AS INT) AS LOGIC
        VAR rows := Layout(logicalLine)
        IF rows:Count > BottomRow-TopRow+1
            RETURN FALSE
        ENDIF
        VAR overflow := Math.Max(0,logicalLine:FirstRow+rows:Count-1-BottomRow)
        IF overflow > 0
            ScrollRowsUp(TopRow,BottomRow,overflow)
            logicalLine:FirstRow -= overflow
            logicalLine:LastRow -= overflow
        ENDIF
        VAR oldCount := logicalLine:LastRow-logicalLine:FirstRow+1
        VAR difference := rows:Count-oldCount
        VAR following := logicalLine:LastRow+1
        IF difference > 0
            VAR movable := BottomRow-following+1-difference
            IF movable > 0
                CopyRows(following,following+difference,movable)
            ENDIF
        ELSEIF difference < 0
            VAR movable := BottomRow-following+1
            IF movable > 0
                CopyRows(following,following+difference,movable)
            ENDIF
            BlankRows(BottomRow+difference+1,BottomRow)
        ENDIF
        logicalLine:LastRow := logicalLine:FirstRow+rows:Count-1
        BlankRows(logicalLine:FirstRow,logicalLine:LastRow)
        FOR VAR index := 0 UPTO rows:Count-1
            VAR row := logicalLine:FirstRow+index
            VAR part := rows[index]
            VAR start := (row-1)*Width
            FOR VAR column := 0 UPTO part:Count-1
                CurrentPage:WriteCell(start+column,logicalLine:Bytes[part:Offset+column],logicalLine:Attributes[part:Offset+column])
            NEXT
            CurrentPage:Lengths[row-1] := part:Count
            CurrentPage:Terminators[row-1] := part:Terminator
        NEXT
        PositionInLine(logicalLine,rows,cursorOffset)
        _lastWasCr := FALSE
        Revision++
        RETURN TRUE
    END METHOD

    PUBLIC METHOD PositionInLine(logicalLine AS BasicLogicalLine, cursorOffset AS INT) AS VOID
        PositionInLine(logicalLine,Layout(logicalLine),cursorOffset)
        Revision++
    END METHOD

    PRIVATE METHOD PositionInLine(logicalLine AS BasicLogicalLine, rows AS List<BasicLineLayoutRow>, cursorOffset AS INT) AS VOID
        cursorOffset := Math.Max(0,cursorOffset)
        FOR VAR index := 0 UPTO rows:Count-1
            VAR part := rows[index]
            VAR finish := part:Offset+part:Count
            IF cursorOffset < finish .OR. (cursorOffset == finish .AND. part:Terminator != BasicLineTerminator.Wrap) .OR. index == rows:Count-1
                _row := logicalLine:FirstRow+index
                _column := Math.Clamp(cursorOffset-part:Offset,0,Width)
                RETURN
            ENDIF
        NEXT
    END METHOD

    PUBLIC METHOD MoveEditorCursor(rowDelta AS INT, columnDelta AS INT) AS VOID
        _row := Math.Clamp(_row+rowDelta,TopRow,BottomRow)
        IF columnDelta != 0
            VAR column := _column+columnDelta
            IF column < 0 .AND. _row > TopRow
                _row--
                column := Width-1
            ELSEIF column >= Width .AND. _row < BottomRow
                _row++
                column := 0
            ENDIF
            _column := Math.Clamp(column,0,Width-1)
        ELSE
            _column := Math.Min(_column,Width-1)
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD EditorHome() AS VOID
        _row := TopRow
        _column := 0
        Revision++
    END METHOD

    PUBLIC METHOD PrepareEditor() AS VOID
        IF _row < TopRow .OR. _row > BottomRow
            _row := Math.Clamp(_row,TopRow,BottomRow)
            _column := 0
            Revision++
        ENDIF
    END METHOD

    PUBLIC METHOD EraseFollowingRows() AS VOID
        IF _row < BottomRow
            BlankRows(_row+1,BottomRow)
            CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
            Revision++
        ENDIF
    END METHOD

    PUBLIC METHOD FinishEditorLine(logicalLine AS BasicLogicalLine) AS VOID
        PositionInLine(logicalLine,logicalLine:Bytes:Count)
    END METHOD
END CLASS
