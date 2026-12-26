USING System
USING System.IO
NAMESPACE XsBasic.Core

// Text-mode state is independent of the host's terminal size and output stream.
PUBLIC SEALED CLASS BasicTextTerminal
    PRIVATE INITONLY _input AS TextReader
    PRIVATE INITONLY _output AS TextWriter
    PRIVATE _cells := CHAR[]{80*25} AS CHAR[]
    PRIVATE _attributes := BYTE[]{80*25} AS BYTE[]
    PRIVATE _row := 1 AS INT
    PRIVATE _column AS INT
    PUBLIC PROPERTY Width AS INT AUTO GET PRIVATE SET := 80
    PUBLIC PROPERTY TopRow AS INT AUTO GET PRIVATE SET := 1
    PUBLIC PROPERTY BottomRow AS INT AUTO GET PRIVATE SET := 24
    PUBLIC PROPERTY Foreground AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY Background AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY Border AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET PRIVATE SET := 6
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET PRIVATE SET := 7

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        _input := input
        _output := output
        Clear(0)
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

    PUBLIC METHOD ReadLine() AS STRING?
        _output:Flush()
        RETURN _input:ReadLine()
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        _output:Write(text)
        FOREACH character AS CHAR IN text
            SWITCH (INT)character
            CASE 13
                _column := 0
            CASE 10
                AdvanceRow()
            CASE 8
                _column := Math.Max(0,_column-1)
            CASE 7
                NOP
            OTHERWISE
                IF _column == Width
                    _column := 0
                    AdvanceRow()
                ENDIF
                VAR index := (_row-1)*Width+_column
                _cells[index] := character
                _attributes[index] := AttributeByte
                _column++
            END SWITCH
        NEXT
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _output:WriteLine()
        _column := 0
        AdvanceRow()
    END METHOD

    PRIVATE METHOD AdvanceRow() AS VOID
        IF _row == BottomRow
            VAR start := (TopRow-1)*Width
            VAR count := (BottomRow-TopRow)*Width
            Array.Copy(_cells,start+Width,_cells,start,count)
            Array.Copy(_attributes,start+Width,_attributes,start,count)
            BlankRows(BottomRow,BottomRow)
        ELSE
            _row := Math.Min(25,_row+1)
        ENDIF
    END METHOD

    PRIVATE METHOD BlankRows(first AS INT, last AS INT) AS VOID
        VAR start := (first-1)*Width
        VAR count := (last-first+1)*Width
        Array.Fill(_cells,' ',start,count)
        Array.Fill(_attributes,AttributeByte,start,count)
    END METHOD

    PUBLIC METHOD Clear(mode AS INT) AS VOID
        IF mode < 0 .OR. mode > 2
            THROW BasicRuntimeException{5}
        ENDIF
        IF mode == 1
            RETURN
        ENDIF
        BlankRows(IIF(mode == 0,1,TopRow),IIF(mode == 0,25,BottomRow))
        _row := TopRow
        _column := 0
    END METHOD

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        IF columns != 40 .AND. columns != 80
            THROW BasicRuntimeException{5}
        ENDIF
        IF columns != Width
            Width := columns
            _cells := CHAR[]{Width*25}
            _attributes := BYTE[]{Width*25}
            Clear(0)
        ENDIF
    END METHOD

    PUBLIC METHOD Locate(row AS INT, column AS INT, visible AS INT, cursorStart AS INT, cursorEnd AS INT) AS VOID
        IF row < TopRow .OR. row > BottomRow .OR. column < 1 .OR. column > Width .OR. visible < 0 .OR. visible > 1 .OR. cursorStart < 0 .OR. cursorStart > 31 .OR. cursorEnd < 0 .OR. cursorEnd > 31
            THROW BasicRuntimeException{5}
        ENDIF
        _row := row
        _column := column-1
        CursorVisible := visible != 0
        SELF:CursorStart := cursorStart
        SELF:CursorEnd := cursorEnd
    END METHOD

    PUBLIC METHOD SetColor(fore AS INT, back AS INT, borderColor AS INT) AS VOID
        IF fore < 0 .OR. fore > 31 .OR. back < 0 .OR. back > 15 .OR. borderColor < 0 .OR. borderColor > 15
            THROW BasicRuntimeException{5}
        ENDIF
        Foreground := fore
        Background := back%8
        Border := borderColor
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        IF first < 1 .OR. last > 24 .OR. first > last
            THROW BasicRuntimeException{5}
        ENDIF
        TopRow := first
        BottomRow := last
        _row := first
        _column := 0
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF row < 1 .OR. row > 25 .OR. column < 1 .OR. column > Width
            THROW BasicRuntimeException{5}
        ENDIF
        VAR index := (row-1)*Width+column-1
        RETURN IIF(attribute,(INT)_attributes[index],(INT)BasicText.Encode(_cells[index]:ToString())[0])
    END METHOD
END CLASS
