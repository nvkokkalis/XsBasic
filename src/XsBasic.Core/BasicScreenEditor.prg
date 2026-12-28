USING System
USING System.Threading
NAMESPACE XsBasic.Core

// The editor operates on the active page's logical lines, including text
// already displayed by LIST or PRINT. Program input protects its prompt.
INTERNAL SEALED CLASS BasicScreenEditor
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE INITONLY _keyboard AS BasicKeyboardDevice
    PRIVATE INITONLY _publisher AS BasicDisplayPublisher?
    PRIVATE INITONLY _echo AS Action<BYTE>
    PRIVATE _insert AS LOGIC
    PRIVATE _inputStart AS INT
    PRIVATE _command AS LOGIC

    PUBLIC CONSTRUCTOR(video AS BasicVideoState, keyboard AS BasicKeyboardDevice, publisher AS BasicDisplayPublisher?, echo AS Action<BYTE>)
        _video := video
        _keyboard := keyboard
        _publisher := publisher
        _echo := echo
    END CONSTRUCTOR

    PUBLIC METHOD ReadLine(commandInput AS LOGIC, suppressNewline AS LOGIC, cancellation AS CancellationToken) AS STRING?
        _command := commandInput
        _inputStart := 0
        _video:PrepareEditor()
        IF !commandInput
            VAR line := _video:ReadLogicalLine()
            _inputStart := line:CursorOffset
            PadLine(line,_inputStart)
            Truncate(line,_inputStart)
            _video:ReplaceLogicalLine(line,_inputStart)
        ENDIF
        _video:SetEditorActive(TRUE)
        Publish()
        TRY
            DO WHILE TRUE
                VAR key := _keyboard:ReadEditorKey(cancellation)
                IF key == NULL
                    RETURN NULL
                ENDIF
                cancellation.ThrowIfCancellationRequested()
                VAR code := BasicKeyMap.EditorCode(key)
                IF code == 3
                    THROW OperationCanceledException{cancellation}
                ENDIF
                IF code >= 0 .AND. code != 13
                    _echo((BYTE)code)
                ENDIF
                VAR line := _video:ReadLogicalLine()
                VAR offset := Math.Max(_inputStart,line:CursorOffset)
                SWITCH code
                CASE 13 // INLRET reads the whole logical line under the cursor.
                    IF !suppressNewline
                        _video:FinishEditorLine(line)
                    ENDIF
                    VAR count := Math.Clamp(line:Bytes:Count-_inputStart,0,255)
                    VAR entered := _keyboard:CodePage:Decode(line:Bytes:GetRange(Math.Min(_inputStart,line:Bytes:Count),count):ToArray())
                    RETURN IIF(commandInput,entered:TrimEnd(' ',(CHAR)10),entered)
                CASE 8 // Destructive backspace within the logical line.
                    IF offset > line:Bytes:Count
                        _video:PositionInLine(line,line:Bytes:Count)
                    ELSEIF offset > _inputStart
                        DeleteAt(line,offset-1,1)
                    ELSEIF commandInput
                        DeleteAt(line,offset,1)
                    ENDIF
                CASE 127
                    DeleteAt(line,offset,1)
                CASE 5 // Ctrl+End
                    Truncate(line,offset)
                    _video:ReplaceLogicalLine(line,Math.Min(offset,line:Bytes:Count))
                    ResetInsert()
                CASE 21 // Ctrl+U or Esc
                CASE 27
                    Truncate(line,_inputStart)
                    _video:ReplaceLogicalLine(line,_inputStart)
                    ResetInsert()
                CASE 18 // Insert
                    _insert := !_insert
                    _video:SetInsertMode(_insert)
                CASE 20 // Function-key label bank
                    _video:AdvanceKeyLabels()
                CASE 28 // Right
                    Move(line,0,1)
                CASE 29 // Left
                    Move(line,0,-1)
                CASE 30 // Up
                    Move(line,-1,0)
                CASE 31 // Down
                    Move(line,1,0)
                CASE 2 // Previous word
                    _video:PositionInLine(line,PreviousWord(line,offset))
                    ResetInsert()
                CASE 6 // Next word
                    _video:PositionInLine(line,NextWord(line,offset))
                    ResetInsert()
                CASE 23 // Delete the next word.
                    DeleteAt(line,offset,NextWord(line,offset)-offset)
                CASE 26 // Ctrl+Z, erase to end of the window.
                    Truncate(line,offset)
                    _video:ReplaceLogicalLine(line,Math.Min(offset,line:Bytes:Count))
                    IF commandInput
                        _video:EraseFollowingRows()
                    ENDIF
                CASE 7
                    ResetInsert()
                    _video:RingBell()
                CASE 9 // Eight-column tab stops.
                    Tab(line,offset)
                CASE 11 // Home
                    IF commandInput
                        _video:EditorHome()
                    ELSE
                        _video:PositionInLine(line,_inputStart)
                    ENDIF
                    ResetInsert()
                CASE 12 // Ctrl+Home
                    IF commandInput
                        _video:Clear(2)
                    ELSE
                        Truncate(line,_inputStart)
                        _video:ReplaceLogicalLine(line,_inputStart)
                    ENDIF
                    ResetInsert()
                CASE 14 // End
                    _video:FinishEditorLine(line)
                    ResetInsert()
                CASE 10 // Explicit logical-line continuation.
                    ContinueLine(line,offset)
                OTHERWISE
                    IF code >= 32
                        TypeByte(line,offset,(BYTE)code,_insert)
                    ENDIF
                END SWITCH
                Publish()
            ENDDO
        FINALLY
            _video:SetEditorActive(FALSE)
            Publish()
        END TRY
    END METHOD

    PRIVATE METHOD MaximumLength() AS INT
        RETURN _inputStart+255
    END METHOD

    PRIVATE METHOD PadLine(line AS BasicLogicalLine, offset AS INT) AS VOID
        DO WHILE line:Bytes:Count < offset
            line:Bytes:Add(32)
            line:Attributes:Add(_video:EditorAttribute)
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD Truncate(line AS BasicLogicalLine, offset AS INT) AS VOID
        IF offset < line:Bytes:Count
            VAR count := line:Bytes:Count-offset
            line:Bytes:RemoveRange(offset,count)
            line:Attributes:RemoveRange(offset,count)
        ENDIF
    END METHOD

    PRIVATE METHOD Recolor(line AS BasicLogicalLine, offset AS INT) AS VOID
        FOR VAR index := offset UPTO line:Attributes:Count-1
            line:Attributes[index] := _video:EditorAttribute
        NEXT
    END METHOD

    PRIVATE METHOD DeleteAt(line AS BasicLogicalLine, offset AS INT, count AS INT) AS VOID
        IF offset < line:Bytes:Count .AND. count > 0
            count := Math.Min(count,line:Bytes:Count-offset)
            line:Bytes:RemoveRange(offset,count)
            line:Attributes:RemoveRange(offset,count)
            Recolor(line,offset)
            _video:ReplaceLogicalLine(line,offset)
        ENDIF
    END METHOD

    PRIVATE METHOD TypeByte(line AS BasicLogicalLine, offset AS INT, character AS BYTE, insert AS LOGIC) AS VOID
        IF offset >= MaximumLength()
            RETURN
        ENDIF
        PadLine(line,offset)
        IF insert .OR. offset == line:Bytes:Count .OR. line:Bytes[offset] == 10
            IF line:Bytes:Count >= MaximumLength()
                RETURN
            ENDIF
            line:Bytes:Insert(offset,character)
            line:Attributes:Insert(offset,_video:EditorAttribute)
            Recolor(line,offset)
        ELSE
            line:Bytes[offset] := character
            line:Attributes[offset] := _video:EditorAttribute
        ENDIF
        _video:ReplaceLogicalLine(line,offset+1)
    END METHOD

    PRIVATE METHOD Tab(line AS BasicLogicalLine, offset AS INT) AS VOID
        VAR spaces := 8-((_video:CursorColumn-1)%8)
        IF _insert
            // SCNDRV LTABIL inserts blanks through the next tab stop.
            IF offset >= MaximumLength()
                RETURN
            ENDIF
            PadLine(line,offset)
            VAR count := Math.Min(spaces,MaximumLength()-line:Bytes:Count)
            IF count > 0
                line:Bytes:InsertRange(offset,Enumerable.Repeat<BYTE>(32,count))
                line:Attributes:InsertRange(offset,Enumerable.Repeat<BYTE>(_video:EditorAttribute,count))
                Recolor(line,offset)
                _video:ReplaceLogicalLine(line,offset+count)
            ENDIF
        ELSE
            VAR target := Math.Min(MaximumLength(),offset+spaces)
            IF target > line:Bytes:Count
                PadLine(line,target)
                _video:ReplaceLogicalLine(line,target)
            ELSE
                _video:PositionInLine(line,target)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD ContinueLine(line AS BasicLogicalLine, offset AS INT) AS VOID
        // SCNDRV LFEED splits existing text only in insert mode. In
        // overwrite mode LFED30 appends at the physical row's end and
        // reuses an existing LF terminator.
        VAR physicalEnd := Math.Max(_inputStart,line:PhysicalEndOffset)
        IF _insert .AND. offset < physicalEnd
            TypeByte(line,offset,10,TRUE)
        ELSEIF physicalEnd < line:Bytes:Count .AND. line:Bytes[physicalEnd] == 10
            _video:PositionInLine(line,physicalEnd+1)
        ELSE
            TypeByte(line,physicalEnd,10,TRUE)
        ENDIF
    END METHOD

    PRIVATE METHOD Move(line AS BasicLogicalLine, rows AS INT, columns AS INT) AS VOID
        ResetInsert()
        IF !_command .AND. columns != 0
            _video:PositionInLine(line,Math.Clamp(line:CursorOffset+columns,_inputStart,line:Bytes:Count))
            RETURN
        ENDIF
        _video:MoveEditorCursor(rows,columns)
        IF !_command
            VAR moved := _video:ReadLogicalLine()
            IF moved:FirstRow != line:FirstRow
                _video:PositionInLine(line,IIF(rows < 0,_inputStart,line:Bytes:Count))
            ELSE
                _video:PositionInLine(line,Math.Clamp(moved:CursorOffset,_inputStart,line:Bytes:Count))
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD PreviousWord(line AS BasicLogicalLine, offset AS INT) AS INT
        offset := Math.Min(offset,line:Bytes:Count)
        DO WHILE offset > _inputStart .AND. !IsWord(line:Bytes[offset-1])
            offset--
        ENDDO
        DO WHILE offset > _inputStart .AND. IsWord(line:Bytes[offset-1])
            offset--
        ENDDO
        RETURN offset
    END METHOD

    PRIVATE STATIC METHOD NextWord(line AS BasicLogicalLine, offset AS INT) AS INT
        DO WHILE offset < line:Bytes:Count .AND. IsWord(line:Bytes[offset])
            offset++
        ENDDO
        DO WHILE offset < line:Bytes:Count .AND. !IsWord(line:Bytes[offset])
            offset++
        ENDDO
        RETURN offset
    END METHOD

    PRIVATE STATIC METHOD IsWord(character AS BYTE) AS LOGIC
        RETURN (character >= 65 .AND. character <= 90) .OR. (character >= 97 .AND. character <= 122) .OR. (character >= 48 .AND. character <= 57)
    END METHOD

    PRIVATE METHOD ResetInsert() AS VOID
        _insert := FALSE
        _video:SetInsertMode(FALSE)
    END METHOD

    PRIVATE METHOD Publish() AS VOID
        _publisher?:Publish(_video,TRUE)
    END METHOD
END CLASS
