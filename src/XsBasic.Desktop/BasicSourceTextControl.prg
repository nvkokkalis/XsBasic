USING System
USING System.Diagnostics.CodeAnalysis
USING System.Drawing
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

// The source editor owns its editing buffer and viewport on the UI thread.
// The detached BASIC document still controls source projection and validation.
INTERNAL SEALED PARTIAL CLASS BasicSourceTextControl INHERIT Control
    PRIVATE INITONLY _buffer := BasicSourceBuffer{} AS BasicSourceBuffer
    PRIVATE _document AS BasicSourceDocument
    PRIVATE INITONLY _vertical := VScrollBar{} AS VScrollBar
    PRIVATE INITONLY _horizontal := HScrollBar{} AS HScrollBar
    PRIVATE _editorFont AS Font?
    PRIVATE _boldFont AS Font?
    PRIVATE _initialized AS LOGIC
    PRIVATE _disposing AS LOGIC

    INTERNAL EVENT CaretChanged AS EventHandler

    INTERNAL PROPERTY SourceDocument AS BasicSourceDocument => _document
    INTERNAL PROPERTY TextLength AS INT => _buffer:TextLength
    INTERNAL PROPERTY CurrentPosition AS INT => _buffer:Caret
    INTERNAL PROPERTY CurrentLine AS INT => _buffer:LineFromPosition(_buffer:Caret)
    INTERNAL PROPERTY CurrentBasicLine AS INT => _document:GetLineNumber(_buffer:LineText(CurrentLine))
    INTERNAL PROPERTY SelectionStart AS INT => _buffer:SelectionStart
    INTERNAL PROPERTY SelectionEnd AS INT => _buffer:SelectionEnd
    INTERNAL PROPERTY SelectedText AS STRING => _buffer:SelectedText
    INTERNAL PROPERTY Modified AS LOGIC => _buffer:Modified
    INTERNAL PROPERTY CanUndo AS LOGIC => _buffer:CanUndo
    INTERNAL PROPERTY CanRedo AS LOGIC => _buffer:CanRedo

    [AllowNull];
    PUBLIC OVERRIDE PROPERTY Text AS STRING
        GET => _buffer:Text
        SET
            _buffer:SetText(VALUE ?? "")
        END SET
    END PROPERTY

    INTERNAL PROPERTY ReadOnly AS LOGIC
        GET => _buffer:ReadOnly
        SET
            _buffer:ReadOnly := VALUE
            SELF:Invalidate()
        END SET
    END PROPERTY

    INTERNAL CONSTRUCTOR(document AS BasicSourceDocument)
        SUPER()
        _document := document
        SELF:SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ;
            ControlStyles.ResizeRedraw | ControlStyles.Selectable | ControlStyles.StandardClick | ControlStyles.StandardDoubleClick,TRUE)
        SELF:TabStop := TRUE
        SELF:AccessibleName := "BASIC source"
        SELF:AccessibleRole := AccessibleRole.Text
        SELF:BackColor := Color.White
        SELF:ForeColor := Color.FromArgb(31,35,41)
        SELF:Cursor := Cursors.IBeam
        _editorFont := Font{"Consolas",12.0,FontStyle.Regular,GraphicsUnit.Point}
        SELF:Font := _editorFont
        _vertical:TabStop := FALSE
        _horizontal:TabStop := FALSE
        _vertical:Cursor := Cursors.Default
        _horizontal:Cursor := Cursors.Default
        _vertical:ValueChanged += SELF:OnScrollChanged
        _horizontal:ValueChanged += SELF:OnScrollChanged
        SELF:Controls:Add(_vertical)
        SELF:Controls:Add(_horizontal)
        _buffer:TextChanged += SELF:OnBufferTextChanged
        _buffer:SelectionChanged += SELF:OnBufferSelectionChanged
        InitializeInteraction()
        _initialized := TRUE
        RebuildMetrics()
        SetSourceDocument(document)
    END CONSTRUCTOR

    INTERNAL METHOD SetSourceDocument(document AS BasicSourceDocument) AS VOID
        _document := document
        _rowCache:Clear()
        _vertical:Value := 0
        _horizontal:Value := 0
        _preferredX := -1
        _buffer:Reset(document:Text)
    END METHOD

    INTERNAL STATIC METHOD StyleFor(kind AS BasicTokenKind) AS INT
        RETURN (INT)kind+1
    END METHOD

    INTERNAL METHOD GetStyleAt(position AS INT) AS INT
        VAR row := _buffer:LineFromPosition(position)
        RETURN _rows[row]:StyleAt(position-_buffer:LineStart(row),_document)
    END METHOD

    INTERNAL METHOD GetColumn(position AS INT) AS INT
        RETURN _buffer:GetColumn(position)
    END METHOD

    INTERNAL METHOD SetSelection(caret AS INT, anchor AS INT) AS VOID
        _preferredX := -1
        _buffer:SetSelection(caret,anchor)
        EnsureCaretVisible()
    END METHOD

    INTERNAL METHOD GotoPosition(position AS INT) AS VOID
        SetSelection(position,position)
    END METHOD

    INTERNAL METHOD ReplaceSelection(text AS STRING) AS VOID
        _buffer:ReplaceSelection(text)
    END METHOD

    INTERNAL METHOD SelectAll() AS VOID
        SetSelection(_buffer:TextLength,0)
    END METHOD

    INTERNAL METHOD Undo() AS VOID
        _buffer:Undo()
    END METHOD

    INTERNAL METHOD Redo() AS VOID
        _buffer:Redo()
    END METHOD

    INTERNAL METHOD SetSavePoint() AS VOID
        _buffer:SetSavePoint()
    END METHOD

    INTERNAL METHOD GoToBasicLine(number AS INT) AS LOGIC
        FOR VAR index := 0 UPTO _buffer:LineCount-1
            IF _document:GetLineNumber(_buffer:LineText(index)) == number
                GotoPosition(_buffer:LineStart(index))
                RETURN TRUE
            ENDIF
        NEXT
        RETURN FALSE
    END METHOD

    INTERNAL METHOD SelectDiagnostic(diagnostic AS BasicSourceException) AS VOID
        IF diagnostic:Row > 0 .AND. diagnostic:Row <= _buffer:LineCount
            VAR row := diagnostic:Row-1
            SetSelection(_buffer:LineEnd(row),_buffer:LineStart(row))
            SELF:Focus()
        ENDIF
    END METHOD

    INTERNAL METHOD FindSource(query AS STRING, matchCase AS LOGIC) AS LOGIC
        _preferredX := -1
        RETURN _buffer:FindSource(query,matchCase)
    END METHOD

    INTERNAL METHOD ReplaceSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS LOGIC
        _preferredX := -1
        RETURN _buffer:ReplaceSource(query,replacement,matchCase)
    END METHOD

    INTERNAL METHOD ReplaceAllSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS INT
        _preferredX := -1
        RETURN _buffer:ReplaceAllSource(query,replacement,matchCase)
    END METHOD

    PRIVATE METHOD OnBufferTextChanged(sender AS OBJECT?, e AS EventArgs) AS VOID
        IF !_initialized .OR. _disposing
            RETURN
        ENDIF
        _preferredX := -1
        RebuildRows()
        LayoutScrollbars()
        SELF:OnTextChanged(EventArgs.Empty)
    END METHOD

    PRIVATE METHOD OnBufferSelectionChanged(sender AS OBJECT?, e AS EventArgs) AS VOID
        IF !_initialized .OR. _disposing
            RETURN
        ENDIF
        EnsureCaretVisible()
        ResetCaretBlink()
        SELF:Invalidate()
        CaretChanged?:Invoke(SELF,EventArgs.Empty)
    END METHOD

    PROTECTED OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing .AND. !_disposing
            _disposing := TRUE
            DisposeInteraction()
            _boldFont?:Dispose()
            _editorFont?:Dispose()
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
