USING System
USING System.Drawing
USING ScintillaNET
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

INTERNAL SEALED CLASS BasicSourceTextControl INHERIT Scintilla
    PRIVATE _document AS BasicSourceDocument
    INTERNAL PROPERTY SourceDocument AS BasicSourceDocument => _document

    INTERNAL CONSTRUCTOR(document AS BasicSourceDocument)
        SUPER()
        _document := document
        SELF:StyleResetDefault()
        SELF:Styles[Style.Default]:Font := "Consolas"
        SELF:Styles[Style.Default]:Size := 12
        SELF:Styles[Style.Default]:ForeColor := Color.FromArgb(31,35,41)
        SELF:Styles[Style.Default]:BackColor := Color.White
        SELF:StyleClearAll()
        SELF:Styles[StyleFor(BasicTokenKind.Keyword)]:ForeColor := Color.FromArgb(31,76,151)
        SELF:Styles[StyleFor(BasicTokenKind.Keyword)]:Bold := TRUE
        SELF:Styles[StyleFor(BasicTokenKind.StringLiteral)]:ForeColor := Color.FromArgb(157,50,37)
        SELF:Styles[StyleFor(BasicTokenKind.Comment)]:ForeColor := Color.FromArgb(38,113,66)
        SELF:Styles[StyleFor(BasicTokenKind.NumberLiteral)]:ForeColor := Color.FromArgb(110,53,139)
        SELF:Styles[StyleFor(BasicTokenKind.DataText)]:ForeColor := Color.FromArgb(126,79,22)
        SELF:Styles[Style.LineNumber]:ForeColor := Color.FromArgb(100,109,119)
        SELF:Styles[Style.LineNumber]:BackColor := Color.FromArgb(242,244,247)
        SELF:Margins[0]:Type := MarginType.Number
        SELF:Margins[0]:Width := SELF:TextWidth(Style.LineNumber,"00000")+12
        SELF:Margins[1]:Width := 0
        SELF:Margins[2]:Width := 0
        SELF:WrapMode := ScintillaNET.WrapMode.None
        SELF:ScrollWidthTracking := TRUE
        SELF:TabWidth := 8
        SELF:UseTabs := TRUE
        SELF:EolMode := Eol.CrLf
        SELF:PasteConvertEndings := TRUE
        SELF:CaretLineBackColor := Color.FromArgb(56,219,232,248)
        // The native control starts in container styling mode. Our BASIC
        // lexer supplies ranges instead of installing a Lexilla lexer.
        SELF:StyleNeeded += SELF:OnStyleNeeded
        SetSourceDocument(document)
    END CONSTRUCTOR

    INTERNAL METHOD SetSourceDocument(document AS BasicSourceDocument) AS VOID
        _document := document
        SELF:Text := document:Text
        SELF:GotoPosition(0)
        SELF:EmptyUndoBuffer()
        ColorizeSource()
        SELF:SetSavePoint()
    END METHOD

    INTERNAL STATIC METHOD StyleFor(kind AS BasicTokenKind) AS INT
        RETURN (INT)kind+1
    END METHOD

    PRIVATE METHOD OnStyleNeeded(sender AS OBJECT?, e AS StyleNeededEventArgs) AS VOID
        VAR first := SELF:LineFromPosition(SELF:GetEndStyled())
        VAR last := SELF:LineFromPosition(e:Position)
        StyleRows(first,last)
    END METHOD

    INTERNAL METHOD ColorizeSource() AS VOID
        StyleRows(0,SELF:Lines:Count-1)
    END METHOD

    PRIVATE METHOD StyleRows(first AS INT, last AS INT) AS VOID
        FOR VAR index := first UPTO last
            VAR row := SELF:Lines[index]
            VAR text := row:Text:TrimEnd((CHAR)13,(CHAR)10)
            SELF:StartStyling(row:Position)
            LOCAL styled := 0 AS INT
            FOREACH span AS BasicSourceSpan IN _document:SyntaxSpans(text)
                IF span:Position > styled
                    SELF:SetStyling(span:Position-styled,0)
                ENDIF
                SELF:SetStyling(span:Length,StyleFor(span:Kind))
                styled := span:Position+span:Length
            NEXT
            IF styled < row:Length
                SELF:SetStyling(row:Length-styled,0)
            ENDIF
        NEXT
    END METHOD

    INTERNAL PROPERTY CurrentBasicLine AS INT => _document:GetLineNumber(SELF:Lines[SELF:CurrentLine]:Text:TrimEnd((CHAR)13,(CHAR)10))

    INTERNAL METHOD GoToBasicLine(number AS INT) AS LOGIC
        FOR VAR index := 0 UPTO SELF:Lines:Count-1
            VAR row := SELF:Lines[index]
            IF _document:GetLineNumber(row:Text:TrimEnd((CHAR)13,(CHAR)10)) == number
                SELF:GotoPosition(row:Position)
                SELF:ScrollCaret()
                RETURN TRUE
            ENDIF
        NEXT
        RETURN FALSE
    END METHOD

    INTERNAL METHOD SelectDiagnostic(diagnostic AS BasicSourceException) AS VOID
        IF diagnostic:Row > 0 .AND. diagnostic:Row <= SELF:Lines:Count
            VAR row := SELF:Lines[diagnostic:Row-1]
            VAR length := row:Text:TrimEnd((CHAR)13,(CHAR)10):Length
            SELF:SetSelection(row:Position+length,row:Position)
            SELF:ScrollCaret()
            SELF:Focus()
        ENDIF
    END METHOD

    INTERNAL METHOD FindSource(query AS STRING, matchCase AS LOGIC) AS LOGIC
        IF query:Length == 0
            RETURN FALSE
        ENDIF
        SELF:SearchFlags := IIF(matchCase,ScintillaNET.SearchFlags.MatchCase,ScintillaNET.SearchFlags.None)
        VAR following := SELF:SelectionEnd
        SELF:SetTargetRange(following,SELF:TextLength)
        VAR found := SELF:SearchInTarget(query)
        IF found < 0 .AND. following > 0
            SELF:SetTargetRange(0,following)
            found := SELF:SearchInTarget(query)
        ENDIF
        IF found < 0
            RETURN FALSE
        ENDIF
        SELF:SetSelection(SELF:TargetEnd,SELF:TargetStart)
        SELF:ScrollCaret()
        RETURN TRUE
    END METHOD

    INTERNAL METHOD ReplaceSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS LOGIC
        IF query:Length == 0
            RETURN FALSE
        ENDIF
        VAR comparison := IIF(matchCase,StringComparison.Ordinal,StringComparison.OrdinalIgnoreCase)
        IF !String.Equals(SELF:SelectedText,query,comparison) .AND. !FindSource(query,matchCase)
            RETURN FALSE
        ENDIF
        SELF:ReplaceSelection(replacement)
        FindSource(query,matchCase)
        RETURN TRUE
    END METHOD

    INTERNAL METHOD ReplaceAllSource(query AS STRING, replacement AS STRING, matchCase AS LOGIC) AS INT
        IF query:Length == 0
            RETURN 0
        ENDIF
        VAR count := 0
        LOCAL position := 0 AS INT
        SELF:SearchFlags := IIF(matchCase,ScintillaNET.SearchFlags.MatchCase,ScintillaNET.SearchFlags.None)
        SELF:BeginUndoAction()
        TRY
            DO WHILE position <= SELF:TextLength
                SELF:SetTargetRange(position,SELF:TextLength)
                IF SELF:SearchInTarget(query) < 0
                    EXIT
                ENDIF
                SELF:ReplaceTarget(replacement)
                position := SELF:TargetEnd
                count++
            ENDDO
        FINALLY
            SELF:EndUndoAction()
        END TRY
        RETURN count
    END METHOD
END CLASS
