USING System
USING System.Diagnostics
USING System.Drawing
USING System.IO
USING System.Threading
USING System.Threading.Tasks
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

PUBLIC SEALED CLASS BasicDesktopForm INHERIT Form
    PRIVATE INITONLY _filename AS STRING?
    PRIVATE INITONLY _keyboard := BasicKeyboardQueue{} AS BasicKeyboardQueue
    PRIVATE INITONLY _publisher := BasicDisplayPublisher{} AS BasicDisplayPublisher
    PRIVATE INITONLY _shutdown := CancellationTokenSource{} AS CancellationTokenSource
    PRIVATE INITONLY _runner AS BasicInteractiveRunner
    PRIVATE INITONLY _display := BasicDisplayControl{} AS BasicDisplayControl
    PRIVATE INITONLY _timer := System.Windows.Forms.Timer{} AS System.Windows.Forms.Timer
    PRIVATE INITONLY _blinkClock := Stopwatch.StartNew() AS Stopwatch
    PRIVATE _worker AS Task?
    PRIVATE _shutdownRequested AS LOGIC
    PRIVATE _disposing AS LOGIC
    PUBLIC PROPERTY ExitCode AS INT AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(filename AS STRING?)
        SUPER()
        _filename := filename
        _runner := BasicInteractiveRunner{BasicTextTerminal{_keyboard,TextWriter.Null,_publisher}}
        SELF:Text := "XsBasic"
        SELF:BackColor := Color.Black
        SELF:ClientSize := Size{800,600}
        SELF:MinimumSize := Size{240,200}
        SELF:KeyPreview := TRUE
        _display:Dock := DockStyle.Fill
        SELF:Controls:Add(_display)
        _timer:Interval := 33
        _timer:Tick += SELF:OnDisplayTick
    END CONSTRUCTOR

    PROTECTED OVERRIDE METHOD OnShown(e AS EventArgs) AS VOID
        SUPER:OnShown(e)
        IF _shutdownRequested
            RETURN
        ENDIF
        _display:Focus()
        _worker := Task.Factory.StartNew({ => _runner:Run(_filename,_shutdown:Token) },CancellationToken.None,TaskCreationOptions.LongRunning,TaskScheduler.Default)
        _timer:Start()
    END METHOD

    PRIVATE METHOD OnDisplayTick(sender AS OBJECT?, e AS EventArgs) AS VOID
        VAR frame := _publisher:Latest
        IF frame != NULL
            VAR elapsed := _blinkClock:ElapsedMilliseconds
            VAR textBlinkVisible := (elapsed/500)%2 == 0
            VAR cursorBlinkVisible := (elapsed/250)%2 == 0
            _display:PresentFrame(frame,textBlinkVisible,cursorBlinkVisible)
        ENDIF
        VAR task := _worker
        IF task != NULL .AND. task:IsCompleted
            _timer:Stop()
            IF task:IsFaulted
                ExitCode := 1
                MessageBox.Show(SELF,task:Exception:GetBaseException():Message,"XsBasic",MessageBoxButtons.OK,MessageBoxIcon.Error)
            ENDIF
            SELF:Close()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD ProcessCmdKey(msg REF Message, keyData AS Keys) AS LOGIC
        VAR code := keyData & Keys.KeyCode
        VAR controlPressed := (keyData & Keys.Control) != Keys.None
        IF code == Keys.Cancel .OR. (controlPressed .AND. (code == Keys.C .OR. code == Keys.Pause))
            _runner:RequestBreak()
            RETURN TRUE
        ENDIF
        IF !controlPressed .AND. (keyData & Keys.Alt) == Keys.None
            IF code == Keys.Enter
                _keyboard:PostCharacter(13)
                RETURN TRUE
            ELSEIF code == Keys.Back
                _keyboard:PostCharacter(8)
                RETURN TRUE
            ENDIF
        ENDIF
        RETURN SUPER:ProcessCmdKey(REF msg,keyData)
    END METHOD

    PROTECTED OVERRIDE METHOD OnKeyPress(e AS KeyPressEventArgs) AS VOID
        SUPER:OnKeyPress(e)
        IF e:Handled
            RETURN
        ENDIF
        VAR character := e:KeyChar
        IF character == (CHAR)8 .OR. character == (CHAR)13
            _keyboard:PostCharacter((BYTE)character)
            e:Handled := TRUE
        ELSEIF character >= (CHAR)32 .AND. character != (CHAR)127
            TRY
                VAR bytes := BasicText.Encode(character:ToString())
                _keyboard:PostCharacter(bytes[0])
            CATCH AS BasicRuntimeException
                // A character outside CP437 has no corresponding keystroke.
                NOP
            END TRY
            e:Handled := TRUE
        ENDIF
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
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing .AND. !_disposing
            _disposing := TRUE
            _timer:Stop()
            _timer:Dispose()
            RequestShutdown()
            TRY
                // Covers disposal before or outside the normal close sequence.
                _worker?:GetAwaiter():GetResult()
            CATCH AS Exception
                ExitCode := 1
            FINALLY
                _keyboard:Dispose()
                _shutdown:Dispose()
            END TRY
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
