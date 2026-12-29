USING System
USING System.Drawing
USING System.Windows.Forms
NAMESPACE XsBasic.Desktop

INTERNAL PARTIAL CLASS BasicSourceTextControl
    PRIVATE INITONLY _caretTimer := System.Windows.Forms.Timer{} AS System.Windows.Forms.Timer
    PRIVATE INITONLY _dragTimer := System.Windows.Forms.Timer{} AS System.Windows.Forms.Timer
    PRIVATE _contextMenu AS ContextMenuStrip?
    PRIVATE _preferredX := -1 AS INT
    PRIVATE _caretVisible AS LOGIC
    PRIVATE _dragging AS LOGIC
    PRIVATE _dragPosition AS Point
    PRIVATE _wheelRemainder AS INT

    PRIVATE METHOD InitializeInteraction() AS VOID
        _caretTimer:Interval := Math.Max(100,SystemInformation.CaretBlinkTime)
        _caretTimer:Tick += SELF:OnCaretTick
        _dragTimer:Interval := 50
        _dragTimer:Tick += SELF:OnDragTick
        _vertical:MouseUp += { sender,e => SELF:Focus() }
        _horizontal:MouseUp += { sender,e => SELF:Focus() }

        VAR menu := ContextMenuStrip{}
        VAR undoItem := ToolStripMenuItem{"Undo"}
        VAR redoItem := ToolStripMenuItem{"Redo"}
        VAR cutItem := ToolStripMenuItem{"Cut"}
        VAR copyItem := ToolStripMenuItem{"Copy"}
        VAR pasteItem := ToolStripMenuItem{"Paste"}
        VAR selectItem := ToolStripMenuItem{"Select all"}
        undoItem:Click += { sender,e => SELF:Undo() }
        redoItem:Click += { sender,e => SELF:Redo() }
        cutItem:Click += { sender,e => SELF:Cut() }
        copyItem:Click += { sender,e => SELF:Copy() }
        pasteItem:Click += { sender,e => SELF:Paste() }
        selectItem:Click += { sender,e => SELF:SelectAll() }
        menu:Items:Add(undoItem)
        menu:Items:Add(redoItem)
        menu:Items:Add(ToolStripSeparator{})
        menu:Items:Add(cutItem)
        menu:Items:Add(copyItem)
        menu:Items:Add(pasteItem)
        menu:Items:Add(ToolStripSeparator{})
        menu:Items:Add(selectItem)
        menu:Opening += { sender,e =>
            undoItem:Enabled := SELF:CanUndo
            redoItem:Enabled := SELF:CanRedo
            cutItem:Enabled := _buffer:HasSelection .AND. !SELF:ReadOnly
            copyItem:Enabled := _buffer:HasSelection
            pasteItem:Enabled := !SELF:ReadOnly .AND. BasicSourceClipboard.HasText()
            selectItem:Enabled := SELF:TextLength != 0
        }
        _contextMenu := menu
        SELF:ContextMenuStrip := menu
    END METHOD

    PRIVATE METHOD DisposeInteraction() AS VOID
        _caretTimer:Stop()
        _dragTimer:Stop()
        _caretTimer:Dispose()
        _dragTimer:Dispose()
        _contextMenu?:Dispose()
    END METHOD

    PRIVATE METHOD CopySelection() AS LOGIC
        IF !_buffer:HasSelection
            RETURN FALSE
        ENDIF
        RETURN BasicSourceClipboard.WriteText(SELF:Handle,_buffer:SelectedText)
    END METHOD

    INTERNAL METHOD Copy() AS VOID
        CopySelection()
    END METHOD

    INTERNAL METHOD Cut() AS VOID
        IF !ReadOnly .AND. CopySelection()
            _buffer:ReplaceSelection("")
        ENDIF
    END METHOD

    INTERNAL METHOD Paste() AS VOID
        IF ReadOnly
            RETURN
        ENDIF
        VAR contents := BasicSourceClipboard.ReadText(SELF:Handle)
        IF contents != NULL
            _buffer:ReplaceSelection(contents)
        ENDIF
    END METHOD

    PRIVATE METHOD ResetCaretBlink() AS VOID
        _caretTimer:Stop()
        _caretVisible := TRUE
        IF SELF:Focused .AND. SystemInformation.CaretBlinkTime > 0
            _caretTimer:Start()
        ENDIF
    END METHOD

    PRIVATE METHOD OnCaretTick(sender AS OBJECT?, e AS EventArgs) AS VOID
        _caretVisible := !_caretVisible
        VAR point := PositionToPoint(CurrentPosition)
        SELF:Invalidate(Rectangle{point:X,point:Y,Math.Max(2,SELF:DeviceDpi/96+1),_rowHeight})
    END METHOD

    PROTECTED OVERRIDE METHOD OnGotFocus(e AS EventArgs) AS VOID
        SUPER:OnGotFocus(e)
        IF _initialized .AND. !_disposing
            ResetCaretBlink()
            SELF:Invalidate()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnLostFocus(e AS EventArgs) AS VOID
        IF _initialized .AND. !_disposing
            _caretTimer:Stop()
            _caretVisible := FALSE
            SELF:Invalidate()
        ENDIF
        SUPER:OnLostFocus(e)
    END METHOD

    PRIVATE METHOD MoveCaret(position AS INT, extendSelection AS LOGIC) AS VOID
        SetSelection(position,IIF(extendSelection,_buffer:Anchor,position))
    END METHOD

    PRIVATE METHOD MoveHorizontal(forward AS LOGIC, byWord AS LOGIC, extendSelection AS LOGIC) AS VOID
        LOCAL position := _buffer:Caret AS INT
        IF _buffer:HasSelection .AND. !extendSelection .AND. !byWord
            position := IIF(forward,_buffer:SelectionEnd,_buffer:SelectionStart)
        ELSEIF forward
            position := IIF(byWord,_buffer:NextWordPosition(position),_buffer:NextPosition(position))
        ELSE
            position := IIF(byWord,_buffer:PreviousWordPosition(position),_buffer:PreviousPosition(position))
        ENDIF
        MoveCaret(position,extendSelection)
    END METHOD

    PRIVATE METHOD MoveVertical(delta AS INT, extendSelection AS LOGIC) AS VOID
        VAR row := CurrentLine
        IF _preferredX < 0
            _preferredX := _rows[row]:OffsetAtPosition(_buffer:Caret-_buffer:LineStart(row))
        ENDIF
        VAR target := Math.Clamp(row+delta,0,_buffer:LineCount-1)
        VAR position := _buffer:LineStart(target)+_rows[target]:PositionAtOffset(_preferredX)
        _buffer:SetSelection(position,IIF(extendSelection,_buffer:Anchor,position))
        EnsureCaretVisible()
    END METHOD

    PROTECTED OVERRIDE METHOD IsInputKey(keyData AS Keys) AS LOGIC
        SWITCH keyData & Keys.KeyCode
        CASE Keys.Left
        CASE Keys.Right
        CASE Keys.Up
        CASE Keys.Down
        CASE Keys.Home
        CASE Keys.End
        CASE Keys.PageUp
        CASE Keys.PageDown
        CASE Keys.Back
        CASE Keys.Delete
        CASE Keys.Tab
        CASE Keys.Enter
            RETURN TRUE
        END SWITCH
        RETURN SUPER:IsInputKey(keyData)
    END METHOD

    PROTECTED OVERRIDE METHOD ProcessCmdKey(msg REF Message, keyData AS Keys) AS LOGIC
        IF keyData == (Keys.Control | Keys.A)
            SelectAll()
            RETURN TRUE
        ELSEIF keyData == (Keys.Control | Keys.C) .OR. keyData == (Keys.Control | Keys.Insert)
            Copy()
            RETURN TRUE
        ELSEIF keyData == (Keys.Control | Keys.X) .OR. keyData == (Keys.Shift | Keys.Delete)
            Cut()
            RETURN TRUE
        ELSEIF keyData == (Keys.Control | Keys.V) .OR. keyData == (Keys.Shift | Keys.Insert)
            Paste()
            RETURN TRUE
        ELSEIF keyData == (Keys.Control | Keys.Z)
            Undo()
            RETURN TRUE
        ELSEIF keyData == (Keys.Control | Keys.Y) .OR. keyData == (Keys.Control | Keys.Shift | Keys.Z)
            Redo()
            RETURN TRUE
        ENDIF
        RETURN SUPER:ProcessCmdKey(REF msg,keyData)
    END METHOD

    PROTECTED OVERRIDE METHOD OnKeyDown(e AS KeyEventArgs) AS VOID
        SUPER:OnKeyDown(e)
        IF e:Handled .OR. e:Alt
            RETURN
        ENDIF
        SWITCH e:KeyCode
        CASE Keys.Left
            MoveHorizontal(FALSE,e:Control,e:Shift)
        CASE Keys.Right
            MoveHorizontal(TRUE,e:Control,e:Shift)
        CASE Keys.Up
            IF e:Control .AND. !e:Shift
                SetScrollPosition(_vertical:Value-1,_horizontal:Value)
            ELSE
                MoveVertical(-1,e:Shift)
            ENDIF
        CASE Keys.Down
            IF e:Control .AND. !e:Shift
                SetScrollPosition(_vertical:Value+1,_horizontal:Value)
            ELSE
                MoveVertical(1,e:Shift)
            ENDIF
        CASE Keys.PageUp
            MoveVertical(-VisibleRowCount,e:Shift)
        CASE Keys.PageDown
            MoveVertical(VisibleRowCount,e:Shift)
        CASE Keys.Home
            MoveCaret(IIF(e:Control,0,_buffer:LineStart(CurrentLine)),e:Shift)
        CASE Keys.End
            MoveCaret(IIF(e:Control,_buffer:TextLength,_buffer:LineEnd(CurrentLine)),e:Shift)
        CASE Keys.Back
            _buffer:DeleteBackward(e:Control)
        CASE Keys.Delete
            _buffer:DeleteForward(e:Control)
        CASE Keys.Enter
            IF e:Control
                RETURN
            ENDIF
            _buffer:ReplaceSelection(e"\r\n")
        CASE Keys.Tab
            IF e:Control
                RETURN
            ENDIF
            _buffer:IndentSelection(e:Shift)
        OTHERWISE
            RETURN
        END SWITCH
        e:Handled := TRUE
        e:SuppressKeyPress := TRUE
    END METHOD

    PROTECTED OVERRIDE METHOD OnKeyPress(e AS KeyPressEventArgs) AS VOID
        SUPER:OnKeyPress(e)
        IF e:Handled
            RETURN
        ENDIF
        IF e:KeyChar == (CHAR)13
            _buffer:ReplaceSelection(e"\r\n")
        ELSEIF e:KeyChar == (CHAR)9
            _buffer:IndentSelection(FALSE)
        ELSEIF !Char.IsControl(e:KeyChar)
            _buffer:ReplaceSelection(e:KeyChar:ToString(),BasicSourceEditKind.Typing)
        ELSE
            RETURN
        ENDIF
        e:Handled := TRUE
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseDown(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseDown(e)
        IF e:Button != MouseButtons.Left
            RETURN
        ENDIF
        SELF:Focus()
        VAR position := PointToPosition(e:Location)
        _preferredX := -1
        IF e:X < _viewport:X
            VAR row := _buffer:LineFromPosition(position)
            VAR following := IIF(row+1 < _buffer:LineCount,_buffer:LineStart(row+1),_buffer:LineEnd(row))
            SetSelection(following,_buffer:LineStart(row))
        ELSEIF e:Clicks >= 2
            _buffer:SelectWord(position)
        ELSE
            VAR extending := (Control.ModifierKeys & Keys.Shift) != Keys.None
            SetSelection(position,IIF(extending,_buffer:Anchor,position))
            _dragging := TRUE
            _dragPosition := e:Location
            SELF:Capture := TRUE
            _dragTimer:Start()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseMove(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseMove(e)
        IF _dragging
            _dragPosition := e:Location
            UpdateDragSelection()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseUp(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseUp(e)
        IF _dragging .AND. e:Button == MouseButtons.Left
            _dragPosition := e:Location
            UpdateDragSelection()
            StopDragging()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseCaptureChanged(e AS EventArgs) AS VOID
        SUPER:OnMouseCaptureChanged(e)
        IF _dragging .AND. !SELF:Capture
            StopDragging()
        ENDIF
    END METHOD

    PRIVATE METHOD StopDragging() AS VOID
        _dragging := FALSE
        _dragTimer:Stop()
        IF SELF:Capture
            SELF:Capture := FALSE
        ENDIF
    END METHOD

    PRIVATE METHOD OnDragTick(sender AS OBJECT?, e AS EventArgs) AS VOID
        IF _dragging .AND. !_viewport:Contains(_dragPosition)
            UpdateDragSelection()
        ENDIF
    END METHOD

    PRIVATE METHOD UpdateDragSelection() AS VOID
        VAR row := _vertical:Value
        VAR offset := _horizontal:Value
        IF _dragPosition:Y < _viewport:Y
            row--
        ELSEIF _dragPosition:Y >= _viewport:Bottom
            row++
        ENDIF
        IF _dragPosition:X < _viewport:X
            offset -= _cellWidth
        ELSEIF _dragPosition:X >= _viewport:Right
            offset += _cellWidth
        ENDIF
        SetScrollPosition(row,offset)
        VAR x := Math.Clamp(_dragPosition:X,_viewport:X,Math.Max(_viewport:X,_viewport:Right-1))
        VAR y := Math.Clamp(_dragPosition:Y,_viewport:Y,Math.Max(_viewport:Y,_viewport:Bottom-1))
        SetSelection(PointToPosition(Point{x,y}),_buffer:Anchor)
    END METHOD

    PROTECTED OVERRIDE METHOD OnMouseWheel(e AS MouseEventArgs) AS VOID
        SUPER:OnMouseWheel(e)
        _wheelRemainder += e:Delta
        VAR steps := _wheelRemainder/120
        _wheelRemainder -= steps*120
        VAR lines := SystemInformation.MouseWheelScrollLines
        IF lines < 0
            lines := VisibleRowCount
        ENDIF
        IF (Control.ModifierKeys & Keys.Shift) != Keys.None
            SetScrollPosition(_vertical:Value,_horizontal:Value-steps*lines*_cellWidth)
        ELSE
            SetScrollPosition(_vertical:Value-steps*lines,_horizontal:Value)
        ENDIF
    END METHOD
END CLASS
