USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicLineTerminator
    EndOfLine
    Wrap
    LineFeed
END ENUM

INTERNAL SEALED CLASS BasicLogicalLine
    PUBLIC PROPERTY FirstRow AS INT AUTO GET SET
    PUBLIC PROPERTY LastRow AS INT AUTO GET SET
    PUBLIC PROPERTY CursorOffset AS INT AUTO GET SET
    PUBLIC PROPERTY Bytes AS List<BYTE> AUTO GET := List<BYTE>{}
    PUBLIC PROPERTY Attributes AS List<BYTE> AUTO GET := List<BYTE>{}

    PUBLIC CONSTRUCTOR(firstRow AS INT)
        SELF:FirstRow := firstRow
        SELF:LastRow := firstRow
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicLineLayoutRow
    PUBLIC PROPERTY Offset AS INT AUTO GET
    PUBLIC PROPERTY Count AS INT AUTO GET
    PUBLIC PROPERTY Terminator AS BasicLineTerminator AUTO GET

    PUBLIC CONSTRUCTOR(offset AS INT, count AS INT, terminator AS BasicLineTerminator)
        SELF:Offset := offset
        SELF:Count := count
        SELF:Terminator := terminator
    END CONSTRUCTOR
END CLASS

// Text-mode state is independent of the host's terminal size and output stream.
// Each text page owns its cells and saved cursor position.
INTERNAL SEALED CLASS BasicTextPage
    PUBLIC PROPERTY Cells AS BYTE[] AUTO GET
    PUBLIC PROPERTY Attributes AS BYTE[] AUTO GET
    PUBLIC PROPERTY Lengths AS INT[] AUTO GET := INT[]{25}
    PUBLIC PROPERTY Terminators AS BasicLineTerminator[] AUTO GET := BasicLineTerminator[]{25}
    PUBLIC PROPERTY Row AS INT AUTO GET SET := 1
    PUBLIC PROPERTY Column AS INT AUTO GET SET

    PUBLIC CONSTRUCTOR(columns AS INT, attribute AS BYTE)
        Cells := BYTE[]{columns*25}
        Attributes := BYTE[]{columns*25}
        Array.Fill(Cells,(BYTE)32)
        Array.Fill(Attributes,attribute)
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    PRIVATE _mode := BasicDisplayMode.EgaText(80) AS BasicDisplayMode
    PUBLIC PROPERTY Revision AS INT64 AUTO GET PRIVATE SET
    PRIVATE _editorActive AS LOGIC
    PRIVATE _insertMode AS LOGIC
    PRIVATE INITONLY _functionKeys AS BasicFunctionKeys
    PRIVATE _keyLabelBank AS INT
    PUBLIC PROPERTY KeyDisplayVisible AS LOGIC AUTO GET PRIVATE SET := TRUE
    PRIVATE _pages AS BasicTextPage[]
    PRIVATE _colorburst AS INT
    PRIVATE _lastWasCr AS LOGIC
    PUBLIC PROPERTY ActivePage AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY VisiblePage AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY PageCount AS INT
        GET
            RETURN _pages:Length
        END GET
    END PROPERTY
    PRIVATE PROPERTY CurrentPage AS BasicTextPage
        GET
            RETURN _pages[ActivePage]
        END GET
    END PROPERTY
    PRIVATE PROPERTY _row AS INT
        GET
            RETURN CurrentPage:Row
        END GET
        SET
            CurrentPage:Row := VALUE
        END SET
    END PROPERTY
    PRIVATE PROPERTY _column AS INT
        GET
            RETURN CurrentPage:Column
        END GET
        SET
            CurrentPage:Column := VALUE
        END SET
    END PROPERTY
    PUBLIC PROPERTY Width AS INT => _mode:Columns
    PUBLIC PROPERTY TopRow AS INT AUTO GET PRIVATE SET := 1
    PUBLIC PROPERTY BottomRow AS INT AUTO GET PRIVATE SET := 24
    PUBLIC PROPERTY Foreground AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY Background AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY Border AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET PRIVATE SET := 6
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY BellHandler AS Action? AUTO GET SET

    PUBLIC CONSTRUCTOR(functionKeys AS BasicFunctionKeys)
        _functionKeys := functionKeys
        ResetPages()
    END CONSTRUCTOR

    PUBLIC PROPERTY Column AS INT
        GET
            RETURN Math.Min(_column,Width-1)
        END GET
    END PROPERTY

    PUBLIC PROPERTY CursorColumn AS INT
        GET
            RETURN IIF(_column == Width,1,_column+1)
        END GET
    END PROPERTY

    PUBLIC PROPERTY CursorRow AS INT
        GET
            RETURN IIF(_column == Width .AND. _row < BottomRow,_row+1,_row)
        END GET
    END PROPERTY

    PRIVATE PROPERTY AttributeByte AS BYTE
        GET
            RETURN (BYTE)((Foreground%16)+Background*16+IIF(Foreground>=16,128,0))
        END GET
    END PROPERTY

    PUBLIC METHOD WriteBytes(bytes AS BYTE[]) AS VOID
        IF bytes:Length == 0
            RETURN
        ENDIF
        FOREACH character AS BYTE IN bytes
            VAR followsCr := _lastWasCr
            _lastWasCr := character == (BYTE)13
            SWITCH (INT)character
            CASE 13
                // GIOSCN SCNOL1 maps CR to CR/LF and consumes a following LF.
                CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
                _column := 0
                AdvanceRow()
            CASE 10
                IF !followsCr
                    CurrentPage:Lengths[_row-1] := Math.Max(CurrentPage:Lengths[_row-1],_column)
                    CurrentPage:Terminators[_row-1] := BasicLineTerminator.LineFeed
                    _column := 0
                    AdvanceRow()
                ENDIF
            CASE 8
                ErasePreviousCharacter()
            CASE 9
                AdvanceTab()
            CASE 11
                _row := TopRow
                _column := 0
            CASE 12
                Clear(2)
            CASE 28
                IF _column < Width-1
                    _column++
                ELSEIF _row < BottomRow
                    _row++
                    _column := 0
                ENDIF
            CASE 29
                IF _column > 0
                    _column--
                ELSEIF _row > TopRow
                    _row--
                    _column := Width-1
                ENDIF
            CASE 30
                _row := Math.Max(TopRow,_row-1)
            CASE 31
                _row := Math.Min(BottomRow,_row+1)
            CASE 7
                RingBell()
            OTHERWISE
                PutCharacter(character)
            END SWITCH
        NEXT
        Revision++
    END METHOD

    PUBLIC METHOD WriteGlyphBytes(bytes AS BYTE[]) AS VOID
        _lastWasCr := FALSE
        FOREACH character AS BYTE IN bytes
            PutCharacter(character)
        NEXT
        IF bytes:Length > 0
            Revision++
        ENDIF
    END METHOD

    PRIVATE METHOD PutCharacter(character AS BYTE) AS VOID
        IF _column == Width
            IF _row > BottomRow
                RETURN
            ENDIF
            CurrentPage:Terminators[_row-1] := BasicLineTerminator.Wrap
            _column := 0
            AdvanceRow()
        ENDIF
        VAR index := (_row-1)*Width+_column
        CurrentPage:Cells[index] := character
        CurrentPage:Attributes[index] := AttributeByte
        _column++
        CurrentPage:Lengths[_row-1] := Math.Max(CurrentPage:Lengths[_row-1],_column)
    END METHOD

    PRIVATE METHOD ErasePreviousCharacter() AS VOID
        IF _column > 0
            _column--
        ELSEIF _row > TopRow .AND. CurrentPage:Terminators[_row-2] == BasicLineTerminator.Wrap
            _row--
            _column := Width-1
        ELSE
            RETURN
        ENDIF
        VAR index := (_row-1)*Width+_column
        CurrentPage:Cells[index] := (BYTE)32
        CurrentPage:Attributes[index] := AttributeByte
        IF _column+1 == CurrentPage:Lengths[_row-1]
            CurrentPage:Lengths[_row-1] := _column
            IF CurrentPage:Terminators[_row-1] == BasicLineTerminator.Wrap .AND. CurrentPage:Lengths[_row] == 0
                CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD AdvanceTab() AS VOID
        VAR target := (_column/8+1)*8
        IF target < Width
            _column := target
        ELSEIF _row < BottomRow
            _row++
            _column := 0
        ENDIF
    END METHOD

    PUBLIC METHOD RingBell() AS VOID
        BellHandler?:Invoke()
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _lastWasCr := FALSE
        CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
        _column := 0
        AdvanceRow()
        Revision++
    END METHOD

    PRIVATE METHOD AdvanceRow() AS VOID
        IF _row == BottomRow
            ScrollRowsUp(TopRow,BottomRow,1)
        ELSE
            _row := Math.Min(25,_row+1)
        ENDIF
    END METHOD

    PRIVATE METHOD BlankRows(first AS INT, last AS INT) AS VOID
        VAR start := (first-1)*Width
        VAR count := (last-first+1)*Width
        Array.Fill(CurrentPage:Cells,(BYTE)32,start,count)
        Array.Fill(CurrentPage:Attributes,AttributeByte,start,count)
        Array.Clear(CurrentPage:Lengths,first-1,last-first+1)
        Array.Fill(CurrentPage:Terminators,BasicLineTerminator.EndOfLine,first-1,last-first+1)
    END METHOD

    PRIVATE METHOD ScrollRowsUp(first AS INT, last AS INT, count AS INT) AS VOID
        VAR movable := last-first+1-count
        IF movable > 0
            CopyRows(first+count,first,movable)
        ENDIF
        BlankRows(last-count+1,last)
    END METHOD

    PRIVATE METHOD CopyRows(source AS INT, destination AS INT, count AS INT) AS VOID
        Array.Copy(CurrentPage:Cells,(source-1)*Width,CurrentPage:Cells,(destination-1)*Width,count*Width)
        Array.Copy(CurrentPage:Attributes,(source-1)*Width,CurrentPage:Attributes,(destination-1)*Width,count*Width)
        Array.Copy(CurrentPage:Lengths,source-1,CurrentPage:Lengths,destination-1,count)
        Array.Copy(CurrentPage:Terminators,source-1,CurrentPage:Terminators,destination-1,count)
    END METHOD

    PUBLIC METHOD Clear(mode AS INT) AS VOID
        IF mode < 0 .OR. mode > 2
            THROW BasicRuntimeException{5}
        ENDIF
        IF mode == 1
            RETURN
        ENDIF
        BlankRows(IIF(mode == 0,1,TopRow),IIF(mode == 0,25,BottomRow))
        IF mode == 2 .AND. TopRow > 1
            CurrentPage:Terminators[TopRow-2] := BasicLineTerminator.EndOfLine
        ENDIF
        _lastWasCr := FALSE
        _row := TopRow
        _column := 0
        IF mode == 0 .AND. KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        IF columns != 40 .AND. columns != 80
            THROW BasicRuntimeException{5}
        ENDIF
        IF columns != Width
            _mode := BasicDisplayMode.EgaText(columns)
            TopRow := 1
            BottomRow := 24
            _lastWasCr := FALSE
            ResetPages()
            Revision++
        ENDIF
    END METHOD

    PRIVATE METHOD ResetPages() AS VOID
        // Default EGA text profile has four addressable pages.
        _pages := BasicTextPage[]{_mode:PageCount}
        FOR VAR index := 0 UPTO _pages:Length-1
            _pages[index] := BasicTextPage{Width,AttributeByte}
            _pages[index]:Row := TopRow
        NEXT
        ActivePage := 0
        VisiblePage := 0
        _row := TopRow
        _column := 0
        _keyLabelBank := 0
        IF KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
    END METHOD

    PUBLIC PROPERTY Colorburst AS INT
        GET
            RETURN _colorburst
        END GET
    END PROPERTY

    PUBLIC METHOD SelectTextScreen(mode AS INT, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        IF mode != 0 .OR. colorburst < 0 .OR. colorburst > 255
            THROW BasicRuntimeException{5}
        ENDIF
        ValidatePage(active)
        ValidatePage(visible)
        IF (_colorburst == 0) != (colorburst == 0)
            Clear(0)
            _pages[active] := BasicTextPage{Width,AttributeByte}
            _pages[active]:Row := TopRow
        ENDIF
        ActivePage := active
        VisiblePage := visible
        _colorburst := colorburst
        _lastWasCr := FALSE
        IF KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
        Revision++
    END METHOD

    PRIVATE METHOD ValidatePage(pageNumber AS INT) AS VOID
        IF pageNumber < 0 .OR. pageNumber >= PageCount
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD CopyPage(source AS INT, destination AS INT) AS VOID
        ValidatePage(source)
        ValidatePage(destination)
        Array.Copy(_pages[source]:Cells,_pages[destination]:Cells,Width*25)
        Array.Copy(_pages[source]:Attributes,_pages[destination]:Attributes,Width*25)
        Array.Copy(_pages[source]:Lengths,_pages[destination]:Lengths,25)
        Array.Copy(_pages[source]:Terminators,_pages[destination]:Terminators,25)
        Revision++
    END METHOD

    PUBLIC METHOD VisibleScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN ReadPageValue(VisiblePage,row,column,attribute)
    END METHOD

    PUBLIC METHOD Locate(row AS INT, column AS INT, visible AS INT, cursorStart AS INT, cursorEnd AS INT) AS VOID
        IF !IsAccessibleRow(row) .OR. column < 1 .OR. column > Width .OR. visible < 0 .OR. visible > 1 .OR. cursorStart < 0 .OR. cursorStart > 31 .OR. cursorEnd < 0 .OR. cursorEnd > 31
            THROW BasicRuntimeException{5}
        ENDIF
        _row := row
        _column := column-1
        CursorVisible := visible != 0
        SELF:CursorStart := cursorStart
        SELF:CursorEnd := cursorEnd
        _lastWasCr := FALSE
        Revision++
    END METHOD

    PUBLIC METHOD SetColor(fore AS INT, back AS INT, borderColor AS INT) AS VOID
        IF fore < 0 .OR. fore > 31 .OR. back < 0 .OR. back > 15 .OR. borderColor < 0 .OR. borderColor > 15
            THROW BasicRuntimeException{5}
        ENDIF
        Foreground := fore
        Background := back%8
        Border := borderColor
        Revision++
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        IF first < 1 .OR. last > 24 .OR. first > last
            THROW BasicRuntimeException{5}
        ENDIF
        TopRow := first
        BottomRow := last
        _row := first
        _column := 0
        _lastWasCr := FALSE
        Revision++
    END METHOD

    PUBLIC METHOD SetEditorActive(active AS LOGIC) AS VOID
        IF _editorActive != active
            _editorActive := active
            _insertMode := FALSE
            Revision++
        ENDIF
    END METHOD

    PUBLIC METHOD CaptureSnapshot() AS BasicTextSnapshot
        VAR shown := _pages[VisiblePage]
        VAR firstScanline := IIF(_editorActive,IIF(_insertMode,_mode:CellHeight/2,_mode:CellHeight-2),CursorStart)
        VAR lastScanline := IIF(_editorActive,_mode:CellHeight-1,CursorEnd)
        RETURN BasicTextSnapshot{Revision,_mode,ActivePage,VisiblePage,shown:Cells,shown:Attributes,shown:Row-1,Math.Min(shown:Column,Width-1),CursorVisible .OR. _editorActive,firstScanline,lastScanline,Border}
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN ReadPageValue(ActivePage,row,column,attribute)
    END METHOD

    PUBLIC METHOD QueryScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF !IsAccessibleRow(row)
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN ScreenValue(row,column,attribute)
    END METHOD

    PRIVATE METHOD IsAccessibleRow(row AS INT) AS LOGIC
        // Row 25 is available for status output with KEY OFF, but never scrolls.
        RETURN (row >= TopRow .AND. row <= BottomRow) .OR. (row == 25 .AND. !KeyDisplayVisible .AND. TopRow == 1 .AND. BottomRow == 24)
    END METHOD

    PRIVATE METHOD ReadPageValue(pageNumber AS INT, row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF row < 1 .OR. row > 25 .OR. column < 1 .OR. column > Width
            THROW BasicRuntimeException{5}
        ENDIF
        VAR index := (row-1)*Width+column-1
        RETURN IIF(attribute,(INT)_pages[pageNumber]:Attributes[index],(INT)_pages[pageNumber]:Cells[index])
    END METHOD
END CLASS
