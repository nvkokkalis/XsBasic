USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text
NAMESPACE XsBasic.Desktop

INTERNAL ENUM BasicSourceEditKind
    Separate
    Typing
    Backspace
    DeleteForward
END ENUM

// Store only the changed range and the selection/revision on either side of
// an edit. A save point remains identifiable when undo or redo reaches it.
INTERNAL SEALED CLASS BasicSourceEdit
    INTERNAL PROPERTY Start AS INT AUTO GET SET
    INTERNAL PROPERTY Removed AS STRING AUTO GET SET
    INTERNAL PROPERTY Inserted AS STRING AUTO GET SET
    INTERNAL PROPERTY BeforeCaret AS INT AUTO GET
    INTERNAL PROPERTY BeforeAnchor AS INT AUTO GET
    INTERNAL PROPERTY BeforeRevision AS INT64 AUTO GET
    INTERNAL PROPERTY AfterCaret AS INT AUTO GET SET
    INTERNAL PROPERTY AfterAnchor AS INT AUTO GET SET
    INTERNAL PROPERTY AfterRevision AS INT64 AUTO GET SET
    INTERNAL PROPERTY Kind AS BasicSourceEditKind AUTO GET

    INTERNAL CONSTRUCTOR(start AS INT, removed AS STRING, inserted AS STRING, caret AS INT, anchor AS INT, revision AS INT64, kind AS BasicSourceEditKind)
        SELF:Start := start
        SELF:Removed := removed
        SELF:Inserted := inserted
        BeforeCaret := caret
        BeforeAnchor := anchor
        BeforeRevision := revision
        SELF:Kind := kind
    END CONSTRUCTOR
END CLASS

// The editable Unicode projection uses UTF-16 offsets and CRLF line breaks.
// BASIC byte validation and preservation of original tokens belong to the
// detached BasicSourceDocument, including temporarily invalid draft text.
INTERNAL SEALED CLASS BasicSourceBuffer
    PRIVATE _text := "" AS STRING
    PRIVATE INITONLY _lineStarts := List<INT>{} AS List<INT>
    PRIVATE INITONLY _undo := List<BasicSourceEdit>{} AS List<BasicSourceEdit>
    PRIVATE INITONLY _redo := List<BasicSourceEdit>{} AS List<BasicSourceEdit>
    PRIVATE _caret AS INT
    PRIVATE _anchor AS INT
    PRIVATE _revision AS INT64
    PRIVATE _nextRevision AS INT64
    PRIVATE _savedRevision AS INT64
    PRIVATE _canMerge AS LOGIC

    INTERNAL EVENT TextChanged AS EventHandler
    INTERNAL EVENT SelectionChanged AS EventHandler

    INTERNAL PROPERTY Text AS STRING => _text
    INTERNAL PROPERTY TextLength AS INT => _text:Length
    INTERNAL PROPERTY LineCount AS INT => _lineStarts:Count
    INTERNAL PROPERTY Caret AS INT => _caret
    INTERNAL PROPERTY Anchor AS INT => _anchor
    INTERNAL PROPERTY SelectionStart AS INT => Math.Min(_caret,_anchor)
    INTERNAL PROPERTY SelectionEnd AS INT => Math.Max(_caret,_anchor)
    INTERNAL PROPERTY HasSelection AS LOGIC => _caret != _anchor
    INTERNAL PROPERTY SelectedText AS STRING => _text:Substring(SelectionStart,SelectionEnd-SelectionStart)
    INTERNAL PROPERTY Modified AS LOGIC => _revision != _savedRevision
    INTERNAL PROPERTY CanUndo AS LOGIC => _undo:Count > 0 .AND. !ReadOnly
    INTERNAL PROPERTY CanRedo AS LOGIC => _redo:Count > 0 .AND. !ReadOnly
    INTERNAL PROPERTY ReadOnly AS LOGIC AUTO GET SET

    INTERNAL CONSTRUCTOR()
        _lineStarts:Add(0)
    END CONSTRUCTOR

    INTERNAL STATIC METHOD NormalizeText(text AS STRING) AS STRING
        IF !text:Contains((CHAR)13) .AND. !text:Contains((CHAR)10)
            RETURN text
        ENDIF
        RETURN text:Replace(e"\r\n",e"\n"):Replace(e"\r",e"\n"):Replace(e"\n",e"\r\n")
    END METHOD

    INTERNAL METHOD Reset(text AS STRING) AS VOID
        _text := NormalizeText(text)
        ReindexLines()
        _undo:Clear()
        _redo:Clear()
        _caret := 0
        _anchor := 0
        _revision := 0
        _nextRevision := 0
        _savedRevision := 0
        _canMerge := FALSE
        NotifyTextChanged()
    END METHOD

    PRIVATE METHOD ReindexLines() AS VOID
        _lineStarts:Clear()
        _lineStarts:Add(0)
        FOR VAR index := 0 UPTO _text:Length-1
            IF _text[index] == (CHAR)10
                _lineStarts:Add(index+1)
            ENDIF
        NEXT
    END METHOD

    INTERNAL METHOD LineFromPosition(position AS INT) AS INT
        VAR index := _lineStarts:BinarySearch(Math.Clamp(position,0,_text:Length))
        RETURN IIF(index >= 0,index,-index-2)
    END METHOD

    INTERNAL METHOD LineStart(row AS INT) AS INT
        RETURN _lineStarts[row]
    END METHOD

    INTERNAL METHOD LineEnd(row AS INT) AS INT
        IF row+1 < _lineStarts:Count
            RETURN _lineStarts[row+1]-2
        ENDIF
        RETURN _text:Length
    END METHOD

    INTERNAL METHOD LineText(row AS INT) AS STRING
        VAR start := LineStart(row)
        RETURN _text:Substring(start,LineEnd(row)-start)
    END METHOD

    INTERNAL METHOD NormalizePosition(position AS INT) AS INT
        VAR result := Math.Clamp(position,0,_text:Length)
        // A CRLF and a UTF-16 surrogate pair are indivisible boundaries.
        IF result > 0 .AND. result < _text:Length
            IF (_text[result-1] == (CHAR)13 .AND. _text[result] == (CHAR)10) .OR. ;
                (Char.IsHighSurrogate(_text[result-1]) .AND. Char.IsLowSurrogate(_text[result]))
                result--
            ENDIF
        ENDIF
        RETURN result
    END METHOD

    INTERNAL METHOD NextPosition(position AS INT) AS INT
        VAR start := NormalizePosition(position)
        IF start == _text:Length
            RETURN start
        ENDIF
        RETURN start+StringInfo.GetNextTextElementLength(_text,start)
    END METHOD

    INTERNAL METHOD PreviousPosition(position AS INT) AS INT
        VAR following := NormalizePosition(position)
        IF following == 0
            RETURN 0
        ENDIF
        VAR start := LineStart(LineFromPosition(following))
        IF start == following
            RETURN start-2
        ENDIF
        DO WHILE start < following
            VAR afterElement := NextPosition(start)
            IF afterElement >= following
                RETURN start
            ENDIF
            start := afterElement
        ENDDO
        RETURN start
    END METHOD

    INTERNAL METHOD GetColumn(position AS INT) AS INT
        VAR following := NormalizePosition(position)
        VAR start := LineStart(LineFromPosition(following))
        LOCAL column := 0 AS INT
        DO WHILE start < following
            IF _text[start] == (CHAR)9
                column += 8-column%8
            ELSE
                column++
            ENDIF
            start := NextPosition(start)
        ENDDO
        RETURN column
    END METHOD

    PRIVATE METHOD WordClass(position AS INT) AS INT
        IF Char.IsWhiteSpace(_text[position])
            RETURN 0
        ENDIF
        IF Char.IsLetterOrDigit(_text,position) .OR. _text[position] == '_'
            RETURN 1
        ENDIF
        RETURN 2
    END METHOD

    INTERNAL METHOD PreviousWordPosition(position AS INT) AS INT
        VAR start := NormalizePosition(position)
        DO WHILE start > 0
            VAR preceding := PreviousPosition(start)
            IF WordClass(preceding) != 0
                EXIT
            ENDIF
            start := preceding
        ENDDO
        IF start == 0
            RETURN 0
        ENDIF
        VAR kind := WordClass(PreviousPosition(start))
        DO WHILE start > 0
            VAR preceding := PreviousPosition(start)
            IF WordClass(preceding) != kind
                EXIT
            ENDIF
            start := preceding
        ENDDO
        RETURN start
    END METHOD

    INTERNAL METHOD NextWordPosition(position AS INT) AS INT
        VAR following := NormalizePosition(position)
        IF following == _text:Length
            RETURN following
        ENDIF
        VAR kind := WordClass(following)
        DO WHILE following < _text:Length .AND. WordClass(following) == kind
            following := NextPosition(following)
        ENDDO
        DO WHILE following < _text:Length .AND. WordClass(following) == 0
            following := NextPosition(following)
        ENDDO
        RETURN following
    END METHOD

    INTERNAL METHOD SelectWord(position AS INT) AS VOID
        VAR start := NormalizePosition(position)
        VAR row := LineFromPosition(start)
        VAR lower := LineStart(row)
        VAR upper := LineEnd(row)
        IF start == upper .AND. start > lower
            start := PreviousPosition(start)
        ENDIF
        IF start >= upper
            SetSelection(start,start)
            RETURN
        ENDIF
        VAR kind := WordClass(start)
        VAR following := NextPosition(start)
        DO WHILE start > lower
            VAR preceding := PreviousPosition(start)
            IF WordClass(preceding) != kind
                EXIT
            ENDIF
            start := preceding
        ENDDO
        DO WHILE following < upper .AND. WordClass(following) == kind
            following := NextPosition(following)
        ENDDO
        SetSelection(following,start)
    END METHOD

    INTERNAL METHOD SetSelection(caret AS INT, anchor AS INT) AS VOID
        _canMerge := FALSE
        VAR newCaret := NormalizePosition(caret)
        VAR newAnchor := NormalizePosition(anchor)
        IF newCaret == _caret .AND. newAnchor == _anchor
            RETURN
        ENDIF
        _caret := newCaret
        _anchor := newAnchor
        SelectionChanged?:Invoke(SELF,EventArgs.Empty)
    END METHOD

    INTERNAL METHOD SetSavePoint() AS VOID
        _savedRevision := _revision
        _canMerge := FALSE
    END METHOD

    INTERNAL METHOD SetText(text AS STRING) AS VOID
        ApplyEdit(0,_text:Length,text,BasicSourceEditKind.Separate)
    END METHOD

    INTERNAL METHOD ReplaceSelection(text AS STRING, kind := BasicSourceEditKind.Separate AS BasicSourceEditKind) AS VOID
        IF HasSelection
            kind := BasicSourceEditKind.Separate
        ENDIF
        ApplyEdit(SelectionStart,SelectionEnd-SelectionStart,text,kind)
    END METHOD

    INTERNAL METHOD DeleteBackward(byWord AS LOGIC) AS VOID
        IF HasSelection
            ReplaceSelection("")
        ELSE
            VAR start := IIF(byWord,PreviousWordPosition(_caret),PreviousPosition(_caret))
            ApplyEdit(start,_caret-start,"",IIF(byWord,BasicSourceEditKind.Separate,BasicSourceEditKind.Backspace))
        ENDIF
    END METHOD

    INTERNAL METHOD DeleteForward(byWord AS LOGIC) AS VOID
        IF HasSelection
            ReplaceSelection("")
        ELSE
            VAR following := IIF(byWord,NextWordPosition(_caret),NextPosition(_caret))
            ApplyEdit(_caret,following-_caret,"",IIF(byWord,BasicSourceEditKind.Separate,BasicSourceEditKind.DeleteForward))
        ENDIF
    END METHOD

    PRIVATE METHOD ChangeText(start AS INT, length AS INT, inserted AS STRING) AS VOID
        _text := String.Concat(_text:Substring(0,start),inserted,_text:Substring(start+length))
        ReindexLines()
    END METHOD

    PRIVATE METHOD ApplyEdit(start AS INT, length AS INT, replacement AS STRING, kind AS BasicSourceEditKind, caretAfter := -1 AS INT, anchorAfter := -1 AS INT) AS VOID
        IF ReadOnly
            RETURN
        ENDIF
        VAR inserted := NormalizeText(replacement)
        VAR removed := _text:Substring(start,length)
        IF removed == inserted
            RETURN
        ENDIF
        VAR edit := BasicSourceEdit{start,removed,inserted,_caret,_anchor,_revision,kind}
        ChangeText(start,length,inserted)
        _caret := NormalizePosition(IIF(caretAfter >= 0,caretAfter,start+inserted:Length))
        _anchor := NormalizePosition(IIF(anchorAfter >= 0,anchorAfter,_caret))
        _nextRevision++
        _revision := _nextRevision
        edit:AfterCaret := _caret
        edit:AfterAnchor := _anchor
        edit:AfterRevision := _revision
        IF !MergeEdit(edit)
            _undo:Add(edit)
        ENDIF
        _redo:Clear()
        _canMerge := kind != BasicSourceEditKind.Separate
        NotifyTextChanged()
    END METHOD

    PRIVATE METHOD MergeEdit(edit AS BasicSourceEdit) AS LOGIC
        IF !_canMerge .OR. _undo:Count == 0 .OR. edit:Kind == BasicSourceEditKind.Separate
            RETURN FALSE
        ENDIF
        VAR previous := _undo[_undo:Count-1]
        IF previous:Kind != edit:Kind .OR. previous:AfterRevision != edit:BeforeRevision .OR. ;
            previous:AfterCaret != edit:BeforeCaret .OR. previous:AfterAnchor != edit:BeforeAnchor
            RETURN FALSE
        ENDIF
        SWITCH edit:Kind
        CASE BasicSourceEditKind.Typing
            IF previous:Removed:Length != 0 .OR. edit:Removed:Length != 0 .OR. edit:Start != previous:Start+previous:Inserted:Length
                RETURN FALSE
            ENDIF
            previous:Inserted += edit:Inserted
        CASE BasicSourceEditKind.Backspace
            IF edit:Start+edit:Removed:Length != previous:Start
                RETURN FALSE
            ENDIF
            previous:Start := edit:Start
            previous:Removed := edit:Removed+previous:Removed
        CASE BasicSourceEditKind.DeleteForward
            IF edit:Start != previous:Start
                RETURN FALSE
            ENDIF
            previous:Removed += edit:Removed
        OTHERWISE
            RETURN FALSE
        END SWITCH
        previous:AfterCaret := edit:AfterCaret
        previous:AfterAnchor := edit:AfterAnchor
        previous:AfterRevision := edit:AfterRevision
        RETURN TRUE
    END METHOD

    INTERNAL METHOD Undo() AS VOID
        IF !CanUndo
            RETURN
        ENDIF
        VAR edit := _undo[_undo:Count-1]
        _undo:RemoveAt(_undo:Count-1)
        ChangeText(edit:Start,edit:Inserted:Length,edit:Removed)
        _caret := edit:BeforeCaret
        _anchor := edit:BeforeAnchor
        _revision := edit:BeforeRevision
        _redo:Add(edit)
        _canMerge := FALSE
        NotifyTextChanged()
    END METHOD

    INTERNAL METHOD Redo() AS VOID
        IF !CanRedo
            RETURN
        ENDIF
        VAR edit := _redo[_redo:Count-1]
        _redo:RemoveAt(_redo:Count-1)
        ChangeText(edit:Start,edit:Removed:Length,edit:Inserted)
        _caret := edit:AfterCaret
        _anchor := edit:AfterAnchor
        _revision := edit:AfterRevision
        _undo:Add(edit)
        _canMerge := FALSE
        NotifyTextChanged()
    END METHOD

    PRIVATE METHOD NotifyTextChanged() AS VOID
        TextChanged?:Invoke(SELF,EventArgs.Empty)
        SelectionChanged?:Invoke(SELF,EventArgs.Empty)
    END METHOD

    INTERNAL METHOD FindSource(query AS STRING, matchCase AS LOGIC) AS LOGIC
        query := NormalizeText(query)
        IF query:Length == 0
            RETURN FALSE
        ENDIF
        VAR comparison := IIF(matchCase,StringComparison.Ordinal,StringComparison.OrdinalIgnoreCase)
        VAR following := SelectionEnd
        VAR found := _text:IndexOf(query,following,comparison)
        IF found < 0 .AND. following > 0
            found := _text:IndexOf(query,0,following,comparison)
        ENDIF
        IF found < 0
            RETURN FALSE
        ENDIF
        SetSelection(found+query:Length,found)
        RETURN TRUE
    END METHOD

    INTERNAL METHOD ReplaceSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS LOGIC
        query := NormalizeText(query)
        IF ReadOnly .OR. query:Length == 0
            RETURN FALSE
        ENDIF
        VAR comparison := IIF(matchCase,StringComparison.Ordinal,StringComparison.OrdinalIgnoreCase)
        IF !String.Equals(SelectedText,query,comparison) .AND. !FindSource(query,matchCase)
            RETURN FALSE
        ENDIF
        ReplaceSelection(replacement)
        FindSource(query,matchCase)
        RETURN TRUE
    END METHOD

    INTERNAL METHOD ReplaceAllSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS INT
        query := NormalizeText(query)
        IF ReadOnly .OR. query:Length == 0
            RETURN 0
        ENDIF
        replacement := NormalizeText(replacement)
        VAR comparison := IIF(matchCase,StringComparison.Ordinal,StringComparison.OrdinalIgnoreCase)
        VAR result := StringBuilder{}
        LOCAL position := 0 AS INT
        LOCAL count := 0 AS INT
        DO WHILE position <= _text:Length
            VAR found := _text:IndexOf(query,position,comparison)
            IF found < 0
                EXIT
            ENDIF
            result:Append(_text,position,found-position):Append(replacement)
            position := found+query:Length
            count++
        ENDDO
        IF count > 0
            result:Append(_text,position,_text:Length-position)
            ApplyEdit(0,_text:Length,result:ToString(),BasicSourceEditKind.Separate)
        ENDIF
        RETURN count
    END METHOD

    INTERNAL METHOD IndentSelection(outdent AS LOGIC) AS VOID
        IF ReadOnly
            RETURN
        ENDIF
        VAR first := LineFromPosition(SelectionStart)
        VAR last := LineFromPosition(SelectionEnd)
        IF last > first .AND. SelectionEnd == LineStart(last)
            last--
        ENDIF
        IF !outdent .AND. first == last
            ReplaceSelection(e"\t")
            RETURN
        ENDIF
        VAR start := LineStart(first)
        VAR following := LineEnd(last)
        VAR changed := StringBuilder{}
        LOCAL removedFirst := 0 AS INT
        FOR VAR row := first UPTO last
            IF row > first
                changed:Append(e"\r\n")
            ENDIF
            VAR line := LineText(row)
            IF outdent
                LOCAL removed := 0 AS INT
                IF line:Length > 0 .AND. line[0] == (CHAR)9
                    removed := 1
                ELSE
                    DO WHILE removed < Math.Min(8,line:Length) .AND. line[removed] == ' '
                        removed++
                    ENDDO
                ENDIF
                IF row == first
                    removedFirst := removed
                ENDIF
                changed:Append(line:Substring(removed))
            ELSE
                changed:Append((CHAR)9):Append(line)
            ENDIF
        NEXT
        VAR replacement := changed:ToString()
        IF HasSelection
            VAR newEnd := start+replacement:Length
            ApplyEdit(start,following-start,replacement,BasicSourceEditKind.Separate,IIF(_caret >= _anchor,newEnd,start),IIF(_caret >= _anchor,start,newEnd))
        ELSE
            VAR newCaret := Math.Max(start,_caret-removedFirst)
            ApplyEdit(start,following-start,replacement,BasicSourceEditKind.Separate,newCaret,newCaret)
        ENDIF
    END METHOD
END CLASS
