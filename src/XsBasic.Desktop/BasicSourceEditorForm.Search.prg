USING System
USING System.Drawing
USING System.Globalization
USING System.Windows.Forms
NAMESPACE XsBasic.Desktop

PUBLIC PARTIAL CLASS BasicSourceEditorForm
    PRIVATE INITONLY _findBar := FlowLayoutPanel{} AS FlowLayoutPanel
    PRIVATE INITONLY _findText := TextBox{} AS TextBox
    PRIVATE INITONLY _replaceText := TextBox{} AS TextBox
    PRIVATE INITONLY _replaceLabel := Label{} AS Label
    PRIVATE INITONLY _replaceButton := Button{} AS Button
    PRIVATE INITONLY _replaceAllButton := Button{} AS Button
    PRIVATE INITONLY _matchCase := CheckBox{} AS CheckBox

    PRIVATE METHOD InitializeSearch() AS VOID
        _findBar:Dock := DockStyle.Top
        _findBar:AutoSize := TRUE
        _findBar:AutoSizeMode := AutoSizeMode.GrowAndShrink
        _findBar:Padding := Padding{6}
        _findBar:WrapContents := TRUE
        VAR findLabel := Label{}
        findLabel:Text := "Find"
        findLabel:AutoSize := TRUE
        findLabel:Margin := Padding{3,8,3,3}
        _findText:Width := 190
        _findText:Name := "FindText"
        _findText:KeyDown += SELF:OnFindKeyDown
        _matchCase:Text := "Match case"
        _matchCase:AutoSize := TRUE
        _matchCase:Margin := Padding{3,6,3,3}
        _replaceLabel:Text := "Replace"
        _replaceLabel:AutoSize := TRUE
        _replaceLabel:Margin := Padding{3,8,3,3}
        _replaceText:Width := 150
        _replaceText:Name := "ReplaceText"
        _replaceButton:Text := "Replace"
        _replaceButton:AutoSize := TRUE
        _replaceButton:Click += SELF:OnReplaceNext
        _replaceAllButton:Text := "Replace all"
        _replaceAllButton:AutoSize := TRUE
        _replaceAllButton:Click += SELF:OnReplaceAll
        VAR nextButton := Button{}
        nextButton:Text := "Find next"
        nextButton:AutoSize := TRUE
        nextButton:Click += SELF:OnFindNext
        VAR closeButton := Button{}
        closeButton:Text := "Close search"
        closeButton:AutoSize := TRUE
        closeButton:Click += { sender,e => HideSearch() }
        _findBar:Controls:Add(findLabel)
        _findBar:Controls:Add(_findText)
        _findBar:Controls:Add(_matchCase)
        _findBar:Controls:Add(nextButton)
        _findBar:Controls:Add(_replaceLabel)
        _findBar:Controls:Add(_replaceText)
        _findBar:Controls:Add(_replaceButton)
        _findBar:Controls:Add(_replaceAllButton)
        _findBar:Controls:Add(closeButton)
        _findBar:Visible := FALSE
    END METHOD

    PRIVATE METHOD OnFind(sender AS OBJECT?, e AS EventArgs) AS VOID
        ShowSearch(FALSE)
    END METHOD

    PRIVATE METHOD OnReplace(sender AS OBJECT?, e AS EventArgs) AS VOID
        ShowSearch(TRUE)
    END METHOD

    PRIVATE METHOD ShowSearch(replacing AS LOGIC) AS VOID
        VAR selected := _source:SelectedText
        IF selected:Length > 0 .AND. !selected:Contains((CHAR)13) .AND. !selected:Contains((CHAR)10)
            _findText:Text := selected
        ENDIF
        _replaceLabel:Visible := replacing
        _replaceText:Visible := replacing
        _replaceButton:Visible := replacing
        _replaceAllButton:Visible := replacing
        _findBar:Visible := TRUE
        _findText:Focus()
        _findText:SelectAll()
    END METHOD

    PRIVATE METHOD HideSearch() AS VOID
        _findBar:Visible := FALSE
        _message:Text := ""
        _source:Focus()
    END METHOD

    PRIVATE METHOD OnFindKeyDown(sender AS OBJECT?, e AS KeyEventArgs) AS VOID
        IF e:KeyCode == Keys.Enter
            e:SuppressKeyPress := TRUE
            OnFindNext(sender,EventArgs.Empty)
        ENDIF
    END METHOD

    PRIVATE METHOD OnFindNext(sender AS OBJECT?, e AS EventArgs) AS VOID
        _message:Text := IIF(_source:FindSource(_findText:Text,_matchCase:Checked),"", "Text not found.")
    END METHOD

    PRIVATE METHOD OnReplaceNext(sender AS OBJECT?, e AS EventArgs) AS VOID
        _message:Text := IIF(_source:ReplaceSource(_findText:Text,_replaceText:Text,_matchCase:Checked),"Replaced text.","Text not found.")
    END METHOD

    PRIVATE METHOD OnReplaceAll(sender AS OBJECT?, e AS EventArgs) AS VOID
        VAR count := _source:ReplaceAllSource(_findText:Text,_replaceText:Text,_matchCase:Checked)
        _message:Text := count:ToString(CultureInfo.InvariantCulture)+" replacement(s)."
    END METHOD

    PRIVATE METHOD OnGoTo(sender AS OBJECT?, e AS EventArgs) AS VOID
        USING VAR dialog := Form{}
        dialog:Text := "Go to BASIC line"
        dialog:FormBorderStyle := FormBorderStyle.FixedDialog
        dialog:StartPosition := FormStartPosition.CenterParent
        dialog:ClientSize := Size{340,100}
        dialog:MinimizeBox := FALSE
        dialog:MaximizeBox := FALSE
        dialog:ShowInTaskbar := FALSE
        VAR entry := FlowLayoutPanel{}
        entry:Dock := DockStyle.Fill
        entry:Padding := Padding{8}
        VAR label := Label{}
        label:Text := "BASIC line number"
        label:AutoSize := TRUE
        label:Margin := Padding{3,8,3,3}
        VAR number := NumericUpDown{}
        number:Minimum := 0
        number:Maximum := 65529
        number:Value := (DECIMAL)Math.Max(0,_source:CurrentBasicLine)
        number:Width := 115
        entry:Controls:Add(label)
        entry:Controls:Add(number)
        VAR buttons := FlowLayoutPanel{}
        buttons:Dock := DockStyle.Bottom
        buttons:AutoSize := TRUE
        buttons:FlowDirection := FlowDirection.RightToLeft
        buttons:Padding := Padding{6}
        VAR cancelButton := Button{}
        cancelButton:Text := "Cancel"
        cancelButton:DialogResult := DialogResult.Cancel
        VAR goButton := Button{}
        goButton:Text := "Go to line"
        goButton:AutoSize := TRUE
        goButton:DialogResult := DialogResult.OK
        buttons:Controls:Add(cancelButton)
        buttons:Controls:Add(goButton)
        dialog:Controls:Add(entry)
        dialog:Controls:Add(buttons)
        dialog:AcceptButton := goButton
        dialog:CancelButton := cancelButton
        IF dialog:ShowDialog(SELF) == DialogResult.OK
            VAR found := _source:GoToBasicLine((INT)number:Value)
            _message:Text := IIF(found,"","BASIC line not found.")
            _source:Focus()
        ENDIF
    END METHOD
END CLASS
