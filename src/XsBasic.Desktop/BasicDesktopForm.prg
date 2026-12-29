USING System
USING System.Diagnostics
USING System.Drawing
USING System.IO
USING System.Runtime.InteropServices
USING System.Threading
USING System.Threading.Tasks
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

PUBLIC SEALED CLASS BasicDesktopForm INHERIT Form IMPLEMENTS IMessageFilter
    PRIVATE INITONLY _filename AS STRING?
    PRIVATE INITONLY _keyboard := BasicKeyboardQueue{} AS BasicKeyboardQueue
    PRIVATE INITONLY _physicalKeyboard AS BasicPhysicalKeyboard
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE INITONLY _publisher := BasicDisplayPublisher{} AS BasicDisplayPublisher
    PRIVATE INITONLY _shutdown := CancellationTokenSource{} AS CancellationTokenSource
    PRIVATE INITONLY _runner AS BasicInteractiveRunner
    PRIVATE INITONLY _display := BasicDisplayControl{} AS BasicDisplayControl
    PRIVATE INITONLY _sourceButton := ToolStripButton{"Edit Source..."} AS ToolStripButton
    PRIVATE INITONLY _timer := System.Windows.Forms.Timer{} AS System.Windows.Forms.Timer
    PRIVATE INITONLY _blinkClock := Stopwatch.StartNew() AS Stopwatch
    PRIVATE _worker AS Task?
    PRIVATE _shutdownRequested AS LOGIC
    PRIVATE _disposing AS LOGIC
    PRIVATE _inputFilterAttached AS LOGIC
    PRIVATE _sourceRequest AS BasicSourceEditSession?
    PRIVATE _sourceWindow AS BasicSourceEditorForm?
    PRIVATE _showingSourceEditor AS LOGIC
    PRIVATE _lastScanCode AS BYTE
    PRIVATE _lastModifiers AS BYTE
    PRIVATE _lastTrapModifiers AS BYTE
    PUBLIC PROPERTY ExitCode AS INT AUTO GET PRIVATE SET

    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD GetKeyState(key AS INT) AS SHORTINT
    [DllImport("user32.dll",EntryPoint := "MapVirtualKeyW")];
    PRIVATE STATIC EXTERN METHOD MapVirtualKey(key AS DWORD, mapType AS DWORD) AS DWORD

    PUBLIC CONSTRUCTOR(filename AS STRING?)
        SELF(filename,BasicPrinters{})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(filename AS STRING?, printers AS BasicPrinters)
        SELF(filename,printers,BasicVideoProfile.Ega)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(filename AS STRING?, printers AS BasicPrinters, profile AS BasicVideoProfile)
        SELF(filename,printers,profile,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(filename AS STRING?, printers AS BasicPrinters, profile AS BasicVideoProfile, doubleMath AS LOGIC)
        SELF(filename,printers,profile,doubleMath,BasicSessionOptions{codePage := printers:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(filename AS STRING?, printers AS BasicPrinters, profile AS BasicVideoProfile, doubleMath AS LOGIC, options AS BasicSessionOptions)
        SUPER()
        _filename := filename
        _codePage := options:CodePage
        _physicalKeyboard := BasicPhysicalKeyboard{_keyboard}
        VAR terminal := BasicTextTerminal{_keyboard,TextWriter.Null,_publisher,profile,_codePage}
        _runner := BasicInteractiveRunner{terminal,printers,doubleMath,options}
        _display:PenInput := _runner:PeripheralInput
        SELF:Text := BasicProductInfo.DisplayName
        SELF:BackColor := Color.Black
        SELF:ClientSize := Size{800,600}
        SELF:MinimumSize := Size{240,200}
        SELF:KeyPreview := TRUE
        _display:Dock := DockStyle.Fill
        VAR toolbar := ToolStrip{}
        toolbar:Dock := DockStyle.Top
        toolbar:GripStyle := ToolStripGripStyle.Hidden
        toolbar:TabStop := FALSE
        _sourceButton:Name := "EditSourceButton"
        _sourceButton:Enabled := FALSE
        _sourceButton:ToolTipText := "Edit the current BASIC program (Ctrl+Shift+E)"
        _sourceButton:Click += SELF:OnEditSource
        toolbar:Items:Add(_sourceButton)
        SELF:Controls:Add(_display)
        SELF:Controls:Add(toolbar)
        _timer:Interval := 33
        _timer:Tick += SELF:OnDisplayTick
    END CONSTRUCTOR

    PROTECTED OVERRIDE METHOD OnShown(e AS EventArgs) AS VOID
        SUPER:OnShown(e)
        IF _shutdownRequested
            RETURN
        ENDIF
        Application.AddMessageFilter(SELF)
        _inputFilterAttached := TRUE
        _display:Focus()
        _worker := Task.Factory.StartNew({ => _runner:Run(_filename,_shutdown:Token) },CancellationToken.None,TaskCreationOptions.LongRunning,TaskScheduler.Default)
        _timer:Start()
    END METHOD

    // Intercept the keypad sequence before WinForms translates either
    // the digit makes or the terminating Alt release into Unicode text.
    // Ordinary keyboard messages still go through the form's key handlers.
    PUBLIC METHOD PreFilterMessage(msg REF Message) AS LOGIC
        VAR down := msg:Msg == 0x100 .OR. msg:Msg == 0x104
        IF !down .AND. msg:Msg != 0x101 .AND. msg:Msg != 0x105
            RETURN FALSE
        ENDIF
        IF !SELF:IsHandleCreated .OR. (msg:HWnd != SELF:Handle .AND. (!_display:IsHandleCreated .OR. msg:HWnd != _display:Handle))
            RETURN FALSE
        ENDIF
        IF _sourceRequest != NULL
            RETURN TRUE
        ENDIF
        VAR virtualKey := (INT)msg:WParam:ToInt64()
        VAR details := msg:LParam:ToInt64()
        VAR scan := (BYTE)((details >> 16) & 255)
        IF scan == 0
            scan := BasicKeyMap.PhysicalScanCode(virtualKey)
        ENDIF
        VAR modifiers := ModifierFlags(Control.ModifierKeys)
        IF (details & 0x20000000) != 0
            modifiers := (BYTE)(modifiers | BasicKeyMap.AltModifier)
        ENDIF
        IF !down .AND. BasicKeyMap.IsAltKey(virtualKey)
            modifiers := (BYTE)(modifiers & (255 ~ BasicKeyMap.AltModifier))
        ENDIF
        VAR flags := ReadTrapModifiers(modifiers,(details & 0x1000000) != 0)
        VAR physical := BasicKeyStroke{0,scan,modifiers,0,flags,!down,TRUE}
        IF _physicalKeyboard:HandleAltCode(virtualKey,physical,Math.Max(1,(INT)(details & 65535)))
            _lastScanCode := scan
            _lastModifiers := modifiers
            _lastTrapModifiers := flags
            RETURN TRUE
        ENDIF
        RETURN FALSE
    END METHOD

    PROTECTED OVERRIDE METHOD OnDeactivate(e AS EventArgs) AS VOID
        _physicalKeyboard:Reset()
        SUPER:OnDeactivate(e)
    END METHOD

    PRIVATE METHOD OnDisplayTick(sender AS OBJECT?, e AS EventArgs) AS VOID
        VAR frame := _publisher:Latest
        IF frame != NULL
            VAR elapsed := _blinkClock:ElapsedMilliseconds
            VAR textBlinkVisible := (elapsed/frame:Mode:Profile:TextBlinkMilliseconds)%2 == 0
            VAR cursorBlinkVisible := (elapsed/frame:Mode:Profile:CursorBlinkMilliseconds)%2 == 0
            _display:PresentFrame(frame,textBlinkVisible,cursorBlinkVisible)
        ENDIF
        VAR task := _worker
        IF task != NULL .AND. task:IsCompleted
            _timer:Stop()
            _sourceWindow?:Abort()
            IF task:IsFaulted
                ExitCode := 1
                MessageBox.Show(SELF,task:Exception:GetBaseException():Message,"XsBasic",MessageBoxButtons.OK,MessageBoxIcon.Error)
            ENDIF
            SELF:Close()
            RETURN
        ENDIF
        _sourceButton:Enabled := !_shutdownRequested .AND. _sourceRequest == NULL .AND. _runner:CanEditSource
        VAR request := _sourceRequest
        IF request != NULL .AND. !_showingSourceEditor .AND. request:Snapshot:IsCompleted
            ShowSourceEditor(request)
        ENDIF
    END METHOD

    PRIVATE METHOD OnEditSource(sender AS OBJECT?, e AS EventArgs) AS VOID
        OpenSourceEditor()
    END METHOD

    INTERNAL METHOD OpenSourceEditor() AS VOID
        IF _sourceRequest != NULL .OR. _shutdownRequested
            RETURN
        ENDIF
        VAR request := _runner:TryOpenSourceEditor()
        IF request != NULL
            _sourceRequest := request
            _sourceButton:Enabled := FALSE
            _physicalKeyboard:Reset()
        ENDIF
    END METHOD

    PRIVATE METHOD ShowSourceEditor(request AS BasicSourceEditSession) AS VOID
        _showingSourceEditor := TRUE
        LOCAL runProgram := FALSE AS LOGIC
        TRY
            VAR document := request:Snapshot:GetAwaiter():GetResult()
            IF !_shutdownRequested
                USING VAR editor := BasicSourceEditorForm{request,document}
                _sourceWindow := editor
                editor:ShowDialog(SELF)
                runProgram := editor:RunRequested
            ENDIF
        CATCH ex AS BasicRuntimeException
            IF !_shutdownRequested
                VAR message := IIF(ex:Code == 5,"The current BASIC program is protected. Load an editable program first.",ex:Message)
                MessageBox.Show(SELF,message,"BASIC source",MessageBoxButtons.OK,MessageBoxIcon.Error)
            ENDIF
        CATCH ex AS Exception
            IF !_shutdownRequested
                MessageBox.Show(SELF,ex:Message,"BASIC source",MessageBoxButtons.OK,MessageBoxIcon.Error)
            ENDIF
        FINALLY
            _sourceWindow := NULL
            request:Close(runProgram .AND. !_shutdownRequested)
            _sourceRequest := NULL
            _showingSourceEditor := FALSE
            IF !_shutdownRequested
                _display:Focus()
            ENDIF
        END TRY
    END METHOD

    PROTECTED OVERRIDE METHOD ProcessCmdKey(msg REF Message, keyData AS Keys) AS LOGIC
        IF _sourceRequest != NULL
            RETURN TRUE
        ENDIF
        IF keyData == (Keys.Control | Keys.Shift | Keys.E) .AND. _runner:CanEditSource
            OpenSourceEditor()
            RETURN TRUE
        ENDIF
        VAR code := keyData & Keys.KeyCode
        VAR controlPressed := (keyData & Keys.Control) != Keys.None
        _lastModifiers := ModifierFlags(keyData)
        _lastScanCode := (BYTE)((msg:LParam:ToInt64() >> 16) & 255)
        _lastTrapModifiers := ReadTrapModifiers(_lastModifiers,(msg:LParam:ToInt64() & 0x1000000) != 0)
        IF code == Keys.Cancel .OR. (controlPressed .AND. (code == Keys.Pause .OR. code == Keys.Scroll))
            VAR breakModifiers := ReadTrapModifiers(4,FALSE)
            IF _runner:CanTrapBreak(breakModifiers)
                _keyboard:PostInterrupt(BasicKeyStroke{0,70,4,0,breakModifiers,FALSE,TRUE})
            ELSE
                _runner:RequestBreak()
            ENDIF
            RETURN TRUE
        ENDIF
        IF controlPressed .AND. code == Keys.C
            _runner:RequestBreak()
            RETURN TRUE
        ENDIF
        VAR scan := IIF(_lastScanCode == 0,BasicKeyMap.PhysicalScanCode((INT)code),_lastScanCode)
        VAR physical := BasicKeyStroke{0,scan,_lastModifiers,0,_lastTrapModifiers,FALSE,TRUE}
        IF _physicalKeyboard:HandleControlKey((INT)code,physical)
            RETURN TRUE
        ENDIF
        VAR translated := BasicKeyMap.FromKey((INT)code,(CHAR)0,_lastModifiers,_lastScanCode,_codePage)
        IF translated != NULL
            _keyboard:Post(translated:WithPhysicalMetadata(_lastTrapModifiers))
            RETURN TRUE
        ENDIF
        IF code == Keys.ShiftKey .OR. code == Keys.ControlKey .OR. code == Keys.Menu .OR. code == Keys.CapsLock .OR. code == Keys.NumLock .OR. code == Keys.Scroll
            _keyboard:Post(BasicKeyStroke{0,_lastScanCode,_lastModifiers,0,_lastTrapModifiers,FALSE,TRUE})
        ENDIF
        RETURN SUPER:ProcessCmdKey(REF msg,keyData)
    END METHOD

    PRIVATE STATIC METHOD ModifierFlags(keyData AS Keys) AS BYTE
        RETURN (BYTE)(IIF((keyData & Keys.Shift) != Keys.None,1,0) | IIF((keyData & Keys.Control) != Keys.None,4,0) | IIF((keyData & Keys.Alt) != Keys.None,8,0))
    END METHOD

    PRIVATE STATIC METHOD ReadTrapModifiers(modifiers AS BYTE, extended AS LOGIC) AS BYTE
        VAR shifts := IIF(GetKeyState(0xA0) < 0,2,0) | IIF(GetKeyState(0xA1) < 0,1,0)
        IF (modifiers & 1) != 0 .AND. shifts == 0
            shifts := 3
        ENDIF
        RETURN (BYTE)((modifiers & 12) | shifts | IIF((GetKeyState(0x91) & 1) != 0,16,0) | IIF((GetKeyState(0x90) & 1) != 0,32,0) | IIF((GetKeyState(0x14) & 1) != 0,64,0) | IIF(extended,128,0))
    END METHOD

    PROTECTED OVERRIDE METHOD OnKeyUp(e AS KeyEventArgs) AS VOID
        SUPER:OnKeyUp(e)
        IF _sourceRequest != NULL
            RETURN
        ENDIF
        VAR scan := BasicKeyMap.PhysicalScanCode((INT)e:KeyCode)
        IF scan == 0
            scan := (BYTE)(MapVirtualKey((DWORD)e:KeyCode,0) & 255)
        ENDIF
        IF scan != 0
            VAR modifiers := ModifierFlags(e:KeyData)
            VAR flags := ReadTrapModifiers(modifiers,(_lastTrapModifiers & 128) != 0 .AND. scan == _lastScanCode)
            VAR physical := BasicKeyStroke{0,scan,modifiers,0,flags,TRUE,TRUE}
            IF !_physicalKeyboard:HandleControlKey((INT)e:KeyCode,physical)
                _keyboard:Post(physical)
            ENDIF
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnKeyPress(e AS KeyPressEventArgs) AS VOID
        SUPER:OnKeyPress(e)
        IF e:Handled .OR. _sourceRequest != NULL
            e:Handled := TRUE
            RETURN
        ENDIF
        VAR translated := BasicKeyMap.CharacterKey(e:KeyChar,_lastScanCode,_lastModifiers,_codePage)
        IF translated != NULL
            _keyboard:Post(translated:WithPhysicalMetadata(_lastTrapModifiers))
        ENDIF
        e:Handled := TRUE
    END METHOD

    PROTECTED OVERRIDE METHOD OnFormClosing(e AS FormClosingEventArgs) AS VOID
        SUPER:OnFormClosing(e)
        IF !e:Cancel
            RequestShutdown()
            // Keep the message loop available until the worker has finished.
            e:Cancel := _worker != NULL .AND. !_worker:IsCompleted
        ENDIF
    END METHOD

    PRIVATE METHOD RequestShutdown() AS VOID
        IF !_shutdownRequested
            _shutdownRequested := TRUE
            _shutdown:Cancel()
            _keyboard:Complete()
            _sourceWindow?:Abort()
            _sourceRequest?:Close()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing .AND. !_disposing
            _disposing := TRUE
            IF _inputFilterAttached
                Application.RemoveMessageFilter(SELF)
                _inputFilterAttached := FALSE
            ENDIF
            _timer:Stop()
            _timer:Dispose()
            RequestShutdown()
            TRY
                // Covers disposal before or outside the normal close sequence.
                _worker?:GetAwaiter():GetResult()
            CATCH AS Exception
                ExitCode := 1
            FINALLY
                TRY
                    _runner:Dispose()
                FINALLY
                    _keyboard:Dispose()
                    _shutdown:Dispose()
                END TRY
            END TRY
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
