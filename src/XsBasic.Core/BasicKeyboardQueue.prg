USING System
USING System.Collections.Concurrent
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC ENUM BasicKeyboardAction
    TogglePrinterEcho
    PrintScreen
    Pause
END ENUM

PUBLIC SEALED CLASS BasicKeyStroke
    PUBLIC PROPERTY CharacterCode AS BYTE AUTO GET
    PUBLIC PROPERTY ScanCode AS BYTE AUTO GET
    PUBLIC PROPERTY Modifiers AS BYTE AUTO GET
    PUBLIC PROPERTY ExtendedCode AS BYTE AUTO GET
    PUBLIC PROPERTY TrapModifiers AS BYTE AUTO GET
    PUBLIC PROPERTY IsRelease AS LOGIC AUTO GET
    PUBLIC PROPERTY IsPhysicalOnly AS LOGIC AUTO GET
    PUBLIC PROPERTY IsExtended AS LOGIC => ExtendedCode != 0
    INTERNAL PROPERTY IsWakeup AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(characterCode AS BYTE)
        SELF(characterCode,0,0,0)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(characterCode AS BYTE, scanCode AS BYTE, modifiers AS BYTE)
        SELF(characterCode,scanCode,modifiers,IIF(characterCode == 0,scanCode,(BYTE)0))
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(characterCode AS BYTE, scanCode AS BYTE, modifiers AS BYTE, extendedCode AS BYTE)
        SELF(characterCode,scanCode,modifiers,extendedCode,modifiers,FALSE,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(characterCode AS BYTE, scanCode AS BYTE, modifiers AS BYTE, extendedCode AS BYTE, trapModifiers AS BYTE, released AS LOGIC, physicalOnly AS LOGIC)
        SELF:CharacterCode := characterCode
        SELF:ScanCode := scanCode
        SELF:Modifiers := modifiers
        SELF:ExtendedCode := extendedCode
        SELF:TrapModifiers := trapModifiers
        SELF:IsRelease := released
        SELF:IsPhysicalOnly := physicalOnly
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(wakeup AS LOGIC)
        IsWakeup := wakeup
    END CONSTRUCTOR

    PUBLIC METHOD WithPhysicalMetadata(flags AS BYTE) AS BasicKeyStroke
        RETURN BasicKeyStroke{CharacterCode,ScanCode,Modifiers,ExtendedCode,flags,FALSE,FALSE}
    END METHOD
END CLASS

PUBLIC INTERFACE IBasicKeySource
    METHOD TryRead() AS BasicKeyStroke?
    METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
    METHOD DiscardPending() AS VOID
    METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
END INTERFACE

PUBLIC INTERFACE IBasicKeyboardActionSource
    METHOD TryReadAction(action OUT BasicKeyboardAction) AS LOGIC
END INTERFACE

// Physical consoles can edit an automatic-line body with cancellable key
// reads. The native terminal and redirected input use their existing readers.
PUBLIC INTERFACE IBasicConsoleLineSource
    METHOD ReadBody(maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC) AS STRING
END INTERFACE

// Optional physical-console editing protocol. The host owns the physical
// redraw, while the terminal receives the current body and cursor position.
PUBLIC INTERFACE IBasicEditableConsoleLineSource
    METHOD ReadEditedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?) AS STRING
END INTERFACE

// A host with multiline body editing can check the BASIC screen's row
// budget before accepting a change. Existing editable hosts retain their
// line-source contract.
PUBLIC INTERFACE IBasicBoundedConsoleLineSource INHERIT IBasicEditableConsoleLineSource
    METHOD ReadBoundedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?, fits AS Func<STRING,LOGIC>) AS STRING
END INTERFACE

// A host posts keys without waiting. The interpreter is the sole consumer.
PUBLIC SEALED CLASS BasicKeyboardQueue IMPLEMENTS IBasicKeySource, IBasicKeyboardActionSource, IDisposable
    PRIVATE INITONLY _keys := BlockingCollection<BasicKeyStroke>{} AS BlockingCollection<BasicKeyStroke>
    PRIVATE INITONLY _ready := ManualResetEventSlim{TRUE} AS ManualResetEventSlim
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE INITONLY _actions := ConcurrentQueue<BasicKeyboardAction>{} AS ConcurrentQueue<BasicKeyboardAction>
    PUBLIC PROPERTY IsPaused AS LOGIC => !_ready:IsSet

    PUBLIC METHOD Post(key AS BasicKeyStroke) AS LOGIC
        RETURN Post(key,FALSE)
    END METHOD

    // Break and cancellation keys remain available even during a pause.
    PUBLIC METHOD PostInterrupt(key AS BasicKeyStroke) AS LOGIC
        RETURN Post(key,TRUE)
    END METHOD

    PRIVATE METHOD Post(key AS BasicKeyStroke, interrupt AS LOGIC) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            IF !_ready:IsSet
                IF interrupt
                    _ready:Set()
                ELSEIF key:IsRelease .OR. key:IsPhysicalOnly
                    RETURN TRUE
                ELSE
                    _ready:Set()
                    RETURN TRUE
                ENDIF
            ENDIF
            RETURN _keys:TryAdd(key)
        CATCH AS InvalidOperationException
            RETURN FALSE
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD PostCharacter(characterCode AS BYTE) AS LOGIC
        RETURN Post(BasicKeyStroke{characterCode})
    END METHOD

    PUBLIC METHOD PostAction(action AS BasicKeyboardAction) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            IF _keys:IsAddingCompleted
                RETURN FALSE
            ENDIF
            IF action == BasicKeyboardAction.Pause
                _ready:Reset()
                RETURN TRUE
            ENDIF
            IF !_ready:IsSet
                _ready:Set()
                RETURN TRUE
            ENDIF
            _actions:Enqueue(action)
            // Wake the interpreter if it is blocked in a keyboard read.
            RETURN _keys:TryAdd(BasicKeyStroke{TRUE})
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD TryReadAction(action OUT BasicKeyboardAction) AS LOGIC
        RETURN _actions:TryDequeue(OUT action)
    END METHOD

    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        IF _ready:IsSet .AND. _keys:TryTake(OUT VAR key)
            RETURN key
        ENDIF
        RETURN NULL
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        TRY
            WaitUntilReady(cancellation)
            VAR key := _keys:Take(cancellation)
            WaitUntilReady(cancellation)
            RETURN key
        CATCH AS InvalidOperationException
            RETURN NULL
        END TRY
    END METHOD

    PUBLIC METHOD Pause() AS VOID
        PostAction(BasicKeyboardAction.Pause)
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        _ready:Wait(cancellation)
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        Monitor.Enter(_gate)
        TRY
            DO WHILE _keys:TryTake(OUT NULL)
                NOP
            ENDDO
            _actions:Clear()
            _ready:Set()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD Complete() AS VOID
        Monitor.Enter(_gate)
        TRY
            _keys:CompleteAdding()
            _ready:Set()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        _keys:Dispose()
        _ready:Dispose()
    END METHOD
END CLASS
