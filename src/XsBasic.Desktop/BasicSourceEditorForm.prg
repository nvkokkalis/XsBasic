USING System
USING System.Drawing
USING System.Globalization
USING System.IO
USING System.Security.Cryptography
USING System.Threading.Tasks
USING System.Windows.Forms
USING ScintillaNET
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

PUBLIC SEALED PARTIAL CLASS BasicSourceEditorForm INHERIT Form
    PRIVATE INITONLY _session AS BasicSourceEditSession
    PRIVATE INITONLY _initialDocument AS BasicSourceDocument
    PRIVATE INITONLY _source AS BasicSourceTextControl
    PRIVATE INITONLY _menu := MenuStrip{} AS MenuStrip
    PRIVATE INITONLY _actions := FlowLayoutPanel{} AS FlowLayoutPanel
    PRIVATE INITONLY _message := ToolStripStatusLabel{} AS ToolStripStatusLabel
    PRIVATE INITONLY _location := ToolStripStatusLabel{} AS ToolStripStatusLabel
    PRIVATE INITONLY _escapeHint := ToolStripStatusLabel{} AS ToolStripStatusLabel
    PRIVATE INITONLY _applyTimer := System.Windows.Forms.Timer{} AS System.Windows.Forms.Timer
    PRIVATE _filePath AS STRING?
    PRIVATE _fileHash AS STRING?
    PRIVATE _format AS BasicProgramFormat
    PRIVATE _pendingApply AS Task<LOGIC>?
    PRIVATE _runAfterApply AS LOGIC
    PRIVATE _accepted AS LOGIC
    PRIVATE _aborted AS LOGIC
    PRIVATE _disposing AS LOGIC
    PUBLIC PROPERTY RunRequested AS LOGIC AUTO GET PRIVATE SET
    INTERNAL PROPERTY SourceControl AS BasicSourceTextControl => _source

    PUBLIC CONSTRUCTOR(session AS BasicSourceEditSession, document AS BasicSourceDocument)
        SUPER()
        _session := session
        _initialDocument := document
        _source := BasicSourceTextControl{document}
        _filePath := document:FilePath
        _fileHash := document:FileHash
        _format := document:Format
        SELF:StartPosition := FormStartPosition.CenterParent
        SELF:ShowInTaskbar := FALSE
        SELF:ClientSize := Size{1000,700}
        SELF:MinimumSize := Size{600,420}
        SELF:AutoScaleMode := AutoScaleMode.Dpi
        SELF:KeyPreview := TRUE
        _source:Name := "SourceText"
        _source:Dock := DockStyle.Fill
        _source:TextChanged += SELF:OnSourceChanged
        _source:UpdateUI += SELF:OnSourceUpdate
        CreateMenus()
        InitializeSearch()
        _actions:Dock := DockStyle.Bottom
        _actions:AutoSize := TRUE
        _actions:Padding := Padding{6}
        _actions:FlowDirection := FlowDirection.RightToLeft
        _actions:Controls:Add(MakeButton("Cancel",SELF:OnCancel))
        _actions:Controls:Add(MakeButton("Run (F5)",SELF:OnRun))
        _actions:Controls:Add(MakeButton("Apply",SELF:OnApply))
        VAR status := StatusStrip{}
        _message:Spring := TRUE
        _message:TextAlign := ContentAlignment.MiddleLeft
        _escapeHint:Text := "␛HH = guest byte"
        _escapeHint:ToolTipText := "A visible escape followed by two hexadecimal digits preserves an embedded control or undefined byte."
        status:ShowItemToolTips := TRUE
        status:Items:Add(_message)
        status:Items:Add(_escapeHint)
        status:Items:Add(ToolStripStatusLabel{"Code page "+document:CodePage:Name})
        status:Items:Add(_location)
        SELF:Controls:Add(_source)
        SELF:Controls:Add(_findBar)
        SELF:Controls:Add(_actions)
        SELF:Controls:Add(status)
        SELF:Controls:Add(_menu)
        SELF:MainMenuStrip := _menu
        _applyTimer:Interval := 20
        _applyTimer:Tick += SELF:OnApplyTick
        UpdateCaption()
        UpdateLocation()
    END CONSTRUCTOR

    PRIVATE METHOD CreateMenus() AS VOID
        VAR fileMenu := ToolStripMenuItem{"&File"}
        AddMenuItem(fileMenu,"&New",Keys.Control | Keys.N,SELF:OnNew)
        AddMenuItem(fileMenu,"&Open...",Keys.Control | Keys.O,SELF:OnOpen)
        AddMenuItem(fileMenu,"&Save",Keys.Control | Keys.S,SELF:OnSave)
        AddMenuItem(fileMenu,"Save &As...",Keys.Control | Keys.Shift | Keys.S,SELF:OnSaveAs)
        fileMenu:DropDownItems:Add(ToolStripSeparator{})
        AddMenuItem(fileMenu,"&Close",Keys.Control | Keys.W,SELF:OnCancel)
        VAR editMenu := ToolStripMenuItem{"&Edit"}
        AddMenuItem(editMenu,"&Undo",Keys.Control | Keys.Z,{ sender,e => _source:Undo() })
        AddMenuItem(editMenu,"&Redo",Keys.Control | Keys.Y,{ sender,e => _source:Redo() })
        editMenu:DropDownItems:Add(ToolStripSeparator{})
        AddMenuItem(editMenu,"Cu&t",Keys.Control | Keys.X,{ sender,e => _source:Cut() })
        AddMenuItem(editMenu,"&Copy",Keys.Control | Keys.C,{ sender,e => _source:Copy() })
        AddMenuItem(editMenu,"&Paste",Keys.Control | Keys.V,{ sender,e => _source:Paste() })
        AddMenuItem(editMenu,"Select &All",Keys.Control | Keys.A,{ sender,e => _source:SelectAll() })
        editMenu:DropDownItems:Add(ToolStripSeparator{})
        AddMenuItem(editMenu,"&Find...",Keys.Control | Keys.F,SELF:OnFind)
        AddMenuItem(editMenu,"&Replace...",Keys.Control | Keys.H,SELF:OnReplace)
        AddMenuItem(editMenu,"&Go to BASIC line...",Keys.Control | Keys.G,SELF:OnGoTo)
        VAR programMenu := ToolStripMenuItem{"&Program"}
        AddMenuItem(programMenu,"&Apply",Keys.Control | Keys.Enter,SELF:OnApply)
        AddMenuItem(programMenu,"&Run",Keys.F5,SELF:OnRun)
        _menu:Items:Add(fileMenu)
        _menu:Items:Add(editMenu)
        _menu:Items:Add(programMenu)
    END METHOD

    PRIVATE STATIC METHOD AddMenuItem(parentMenu AS ToolStripMenuItem, title AS STRING, shortcut AS Keys, handler AS EventHandler) AS VOID
        VAR item := ToolStripMenuItem{title}
        item:ShortcutKeys := shortcut
        item:Click += handler
        parentMenu:DropDownItems:Add(item)
    END METHOD

    PRIVATE STATIC METHOD MakeButton(title AS STRING, handler AS EventHandler) AS Button
        VAR button := Button{}
        button:Text := title
        button:AutoSize := TRUE
        button:MinimumSize := Size{92,30}
        button:Click += handler
        RETURN button
    END METHOD

    PROTECTED OVERRIDE METHOD OnShown(e AS EventArgs) AS VOID
        SUPER:OnShown(e)
        _source:Focus()
    END METHOD

    PRIVATE METHOD OnSourceChanged(sender AS OBJECT?, e AS EventArgs) AS VOID
        _message:Text := ""
        UpdateCaption()
        UpdateLocation()
    END METHOD

    PRIVATE METHOD OnSourceUpdate(sender AS OBJECT?, e AS UpdateUIEventArgs) AS VOID
        UpdateLocation()
    END METHOD

    PRIVATE METHOD UpdateCaption() AS VOID
        VAR displayName := IIF(_filePath == NULL,"Current program",Path.GetFileName(_filePath))
        SELF:Text := "XsBasic - Source Editor - "+displayName+IIF(_source:Modified," *","")
        _escapeHint:Visible := _source:Text:Contains('␛')
    END METHOD

    PRIVATE METHOD UpdateLocation() AS VOID
        VAR number := _source:CurrentBasicLine
        VAR row := (_source:CurrentLine+1):ToString(CultureInfo.InvariantCulture)
        VAR column := (_source:GetColumn(_source:CurrentPosition)+1):ToString(CultureInfo.InvariantCulture)
        _location:Text := "Row "+row+", Col "+column+IIF(number >= 0,"  |  BASIC "+number:ToString(CultureInfo.InvariantCulture),"")
    END METHOD

    PRIVATE METHOD LoadDocument(document AS BasicSourceDocument) AS VOID
        _filePath := document:FilePath
        _fileHash := document:FileHash
        _format := document:Format
        _source:SetSourceDocument(document)
        UpdateCaption()
        UpdateLocation()
    END METHOD

    PRIVATE METHOD OnNew(sender AS OBJECT?, e AS EventArgs) AS VOID
        IF ConfirmReplace()
            LoadDocument(BasicSourceDocument{BasicProgram{_source:SourceDocument:CodePage}})
        ENDIF
    END METHOD

    PRIVATE METHOD OnOpen(sender AS OBJECT?, e AS EventArgs) AS VOID
        USING VAR dialog := OpenFileDialog{}
        dialog:Title := "Open BASIC source"
        dialog:Filter := "BASIC programs (*.bas;*.asc)|*.bas;*.asc|All files (*.*)|*.*"
        dialog:RestoreDirectory := TRUE
        IF _filePath != NULL
            dialog:InitialDirectory := Path.GetDirectoryName(_filePath)
        ENDIF
        IF dialog:ShowDialog(SELF) != DialogResult.OK
            RETURN
        ENDIF
        OpenSourceFile(dialog:FileName)
    END METHOD

    INTERNAL METHOD OpenSourceFile(filename AS STRING) AS LOGIC
        TRY
            VAR document := BasicSourceDocument.Open(filename,_source:SourceDocument:CodePage)
            IF ConfirmReplace()
                LoadDocument(document)
                RETURN TRUE
            ENDIF
        CATCH ex AS BasicRuntimeException
            IF ex:Code == 5
                ShowError("The selected BASIC program is protected or cannot be opened for source editing.")
            ELSE
                ShowFailure(ex)
            ENDIF
        CATCH ex AS Exception WHEN ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS ArgumentException .OR. ex IS NotSupportedException
            ShowFailure(ex)
        END TRY
        RETURN FALSE
    END METHOD

    PRIVATE METHOD ConfirmReplace() AS LOGIC
        IF !_source:Modified
            RETURN TRUE
        ENDIF
        VAR choice := MessageBox.Show(SELF,"Save the changes to this source before replacing it?","BASIC source",MessageBoxButtons.YesNoCancel,MessageBoxIcon.Question)
        SWITCH choice
        CASE DialogResult.Yes
            RETURN SaveSource(FALSE)
        CASE DialogResult.No
            RETURN TRUE
        OTHERWISE
            RETURN FALSE
        END SWITCH
    END METHOD

    PRIVATE METHOD OnSave(sender AS OBJECT?, e AS EventArgs) AS VOID
        SaveSource(FALSE)
    END METHOD

    PRIVATE METHOD OnSaveAs(sender AS OBJECT?, e AS EventArgs) AS VOID
        SaveSource(TRUE)
    END METHOD

    PRIVATE METHOD SaveSource(saveAs AS LOGIC) AS LOGIC
        TRY
            VAR draft := _source:SourceDocument:Parse(_source:Text)
            VAR filename := _filePath
            VAR selectedFormat := _format
            IF saveAs .OR. filename == NULL
                USING VAR dialog := SaveFileDialog{}
                dialog:Title := "Save BASIC source"
                dialog:Filter := "ASCII BASIC source (*.bas)|*.bas|Tokenized BASIC program (*.bas)|*.bas"
                dialog:FilterIndex := IIF(selectedFormat == BasicProgramFormat.Tokenized,2,1)
                dialog:DefaultExt := "bas"
                dialog:AddExtension := TRUE
                dialog:OverwritePrompt := TRUE
                dialog:RestoreDirectory := TRUE
                dialog:FileName := IIF(filename == NULL,"PROGRAM.BAS",Path.GetFileName(filename))
                IF filename != NULL
                    dialog:InitialDirectory := Path.GetDirectoryName(filename)
                ENDIF
                IF dialog:ShowDialog(SELF) != DialogResult.OK
                    RETURN FALSE
                ENDIF
                filename := dialog:FileName
                selectedFormat := IIF(dialog:FilterIndex == 2,BasicProgramFormat.Tokenized,BasicProgramFormat.Ascii)
            ELSEIF FileChanged(filename)
                IF MessageBox.Show(SELF,"The source file changed on disk. Overwrite it with the editor's draft?","BASIC source",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2) != DialogResult.Yes
                    RETURN FALSE
                ENDIF
            ENDIF
            RETURN SaveDraftTo(draft,filename,selectedFormat)
        CATCH ex AS Exception WHEN ex IS BasicSourceException .OR. ex IS BasicRuntimeException .OR. ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS ArgumentException .OR. ex IS NotSupportedException
            ShowFailure(ex)
            RETURN FALSE
        END TRY
    END METHOD

    INTERNAL METHOD SaveDraftTo(draft AS BasicSourceDraft, filename AS STRING, selectedFormat AS BasicProgramFormat) AS LOGIC
        LOCAL fingerprint AS STRING
        TRY
            fingerprint := draft:Save(filename,selectedFormat)
        CATCH ex AS BasicSourceCanonicalizationException
            IF MessageBox.Show(SELF,ex:Message,"ASCII listing",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2) != DialogResult.Yes
                RETURN FALSE
            ENDIF
            fingerprint := draft:Save(filename,selectedFormat,TRUE)
        END TRY
        _filePath := filename
        _fileHash := fingerprint
        _format := selectedFormat
        _source:SetSavePoint()
        UpdateCaption()
        _message:Text := "Saved "+Path.GetFileName(filename)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD FileChanged(filename AS STRING) AS LOGIC
        RETURN _fileHash == NULL .OR. !File.Exists(filename) .OR. Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(filename))) != _fileHash
    END METHOD

    PRIVATE METHOD OnApply(sender AS OBJECT?, e AS EventArgs) AS VOID
        BeginApply(FALSE)
    END METHOD

    PRIVATE METHOD OnRun(sender AS OBJECT?, e AS EventArgs) AS VOID
        BeginApply(TRUE)
    END METHOD

    INTERNAL METHOD BeginApply(runProgram AS LOGIC) AS VOID
        IF _pendingApply != NULL
            RETURN
        ENDIF
        TRY
            VAR draft := _source:SourceDocument:Parse(_source:Text)
            _runAfterApply := runProgram
            _pendingApply := _session:ApplyAsync(draft)
            SetApplying(TRUE)
            _message:Text := "Applying source..."
            _applyTimer:Start()
        CATCH ex AS BasicSourceException
            ShowFailure(ex)
        END TRY
    END METHOD

    PRIVATE METHOD SetApplying(applying AS LOGIC) AS VOID
        _source:ReadOnly := applying
        _menu:Enabled := !applying
        _actions:Enabled := !applying
        _findBar:Enabled := !applying
    END METHOD

    PRIVATE METHOD OnApplyTick(sender AS OBJECT?, e AS EventArgs) AS VOID
        VAR task := _pendingApply
        IF task == NULL .OR. !task:IsCompleted
            RETURN
        ENDIF
        _applyTimer:Stop()
        _pendingApply := NULL
        TRY
            task:GetAwaiter():GetResult()
            RunRequested := _runAfterApply
            _accepted := TRUE
            SELF:Close()
        CATCH ex AS Exception
            SetApplying(FALSE)
            ShowFailure(ex)
        END TRY
    END METHOD

    PRIVATE METHOD ShowFailure(failure AS Exception) AS VOID
        VAR diagnostic := failure ASTYPE BasicSourceException
        IF diagnostic != NULL .AND. diagnostic:Row > 0
            _source:SelectDiagnostic(diagnostic)
            ShowError("Row "+diagnostic:Row:ToString(CultureInfo.InvariantCulture)+", column "+diagnostic:Column:ToString(CultureInfo.InvariantCulture)+": "+diagnostic:Message)
        ELSE
            ShowError(failure:Message)
        ENDIF
    END METHOD

    PRIVATE METHOD ShowError(message AS STRING) AS VOID
        _message:Text := message
        MessageBox.Show(SELF,message,"BASIC source",MessageBoxButtons.OK,MessageBoxIcon.Error)
        _source:Focus()
    END METHOD

    PRIVATE METHOD OnCancel(sender AS OBJECT?, e AS EventArgs) AS VOID
        SELF:Close()
    END METHOD

    INTERNAL METHOD Abort() AS VOID
        _aborted := TRUE
        _applyTimer:Stop()
        SELF:Close()
    END METHOD

    PROTECTED OVERRIDE METHOD ProcessCmdKey(msg REF Message, keyData AS Keys) AS LOGIC
        IF keyData == Keys.Escape .AND. _pendingApply == NULL
            IF _findBar:Visible
                HideSearch()
            ELSE
                SELF:Close()
            ENDIF
            RETURN TRUE
        ENDIF
        RETURN SUPER:ProcessCmdKey(REF msg,keyData)
    END METHOD

    PROTECTED OVERRIDE METHOD OnFormClosing(e AS FormClosingEventArgs) AS VOID
        SUPER:OnFormClosing(e)
        IF e:Cancel .OR. _accepted .OR. _aborted
            RETURN
        ENDIF
        IF _pendingApply != NULL
            e:Cancel := TRUE
        ELSEIF !Object.ReferenceEquals(_source:SourceDocument,_initialDocument) .OR. _source:Text != _initialDocument:Text
            e:Cancel := MessageBox.Show(SELF,"Close the editor without applying its changes to the current BASIC program?","BASIC source",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2) != DialogResult.Yes
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing .AND. !_disposing
            _disposing := TRUE
            _applyTimer:Stop()
            _applyTimer:Dispose()
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
