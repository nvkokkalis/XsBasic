USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// The same logical keystrokes feed the editor and both keyboard functions.
INTERNAL SEALED CLASS BasicKeyboardDevice
    PRIVATE INITONLY _source AS IBasicKeySource
    PRIVATE INITONLY _queue AS BasicKeyboardQueue?
    PRIVATE INITONLY _expanded := Queue<BasicKeyStroke>{} AS Queue<BasicKeyStroke>
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PUBLIC PROPERTY FunctionKeys AS BasicFunctionKeys AUTO GET := BasicFunctionKeys{}
    PUBLIC PROPERTY ActionHandler AS Action<BasicKeyboardAction>? AUTO GET SET

    PUBLIC CONSTRUCTOR(source AS IBasicKeySource)
        _source := source
        _queue := source ASTYPE BasicKeyboardQueue
    END CONSTRUCTOR

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        DO WHILE TRUE
            WaitUntilReady(cancellation)
            VAR pending := TakeExpanded(cancellation)
            IF pending != NULL
                RETURN pending
            ENDIF
            VAR key := _source:Read(cancellation)
            IF key != NULL .AND. key:IsWakeup
                LOOP
            ENDIF
            RETURN Expand(key,cancellation)
        ENDDO
    END METHOD

    PUBLIC METHOD ReadEditorKey(cancellation AS CancellationToken) AS BasicKeyStroke?
        VAR key := Read(cancellation)
        IF key != NULL .AND. key:IsExtended .AND. (key:Modifiers & BasicKeyMap.AltModifier) != 0 .AND. key:ExtendedCode == key:ScanCode
            VAR shortcut := BasicFunctionKeys.AltKeyword(key:ScanCode)
            IF shortcut != NULL
                RETURN ExpandBytes(BasicText.Encode(shortcut),cancellation)
            ENDIF
        ENDIF
        RETURN key
    END METHOD

    PUBLIC METHOD Inkey(cancellation AS CancellationToken) AS STRING
        LOCAL key AS BasicKeyStroke?
        DO WHILE TRUE
            WaitUntilReady(cancellation)
            key := TakeExpanded(cancellation) ?? _source:TryRead()
            IF key == NULL .OR. !key:IsWakeup
                EXIT
            ENDIF
        ENDDO
        key := Expand(key,cancellation)
        IF key == NULL
            RETURN ""
        ENDIF
        // GIOKYB INKEY/INKMAP returns a single byte or NUL and e-ASCII code.
        RETURN BasicText.Decode(IIF(key:IsExtended,<BYTE>{0,key:ExtendedCode},<BYTE>{key:CharacterCode}))
    END METHOD

    PUBLIC METHOD ReadFixed(count AS INT, cancellation AS CancellationToken) AS STRING
        VAR bytes := BYTE[]{count}
        FOR VAR index := 0 UPTO count-1
            VAR key := Read(cancellation)
            IF key == NULL
                THROW BasicRuntimeException{62}
            ENDIF
            // INFMAP maps navigation and other extended keystrokes to NUL.
            bytes[index] := IIF(key:IsExtended,(BYTE)0,key:CharacterCode)
        NEXT
        RETURN BasicText.Decode(bytes)
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        _source:WaitUntilReady(cancellation)
        IF _queue != NULL
            DO WHILE _queue:TryReadAction(OUT VAR action)
                cancellation.ThrowIfCancellationRequested()
                ActionHandler?:Invoke(action)
            ENDDO
        ENDIF
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        Monitor.Enter(_gate)
        TRY
            _expanded:Clear()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
        _source:DiscardPending()
    END METHOD

    PRIVATE METHOD TakeExpanded(cancellation AS CancellationToken) AS BasicKeyStroke?
        Monitor.Enter(_gate)
        TRY
            cancellation.ThrowIfCancellationRequested()
            RETURN IIF(_expanded:Count == 0,NULL,_expanded:Dequeue())
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD Expand(key AS BasicKeyStroke?, cancellation AS CancellationToken) AS BasicKeyStroke?
        IF key != NULL .AND. key:IsExtended .AND. key:ExtendedCode >= 59 .AND. key:ExtendedCode <= 68
            VAR definition := FunctionKeys:GetDefinition(key:ExtendedCode-58)
            IF definition:Length > 0
                RETURN ExpandBytes(definition,cancellation)
            ENDIF
        ENDIF
        RETURN key
    END METHOD

    PRIVATE METHOD ExpandBytes(bytes AS BYTE[], cancellation AS CancellationToken) AS BasicKeyStroke
        Monitor.Enter(_gate)
        TRY
            cancellation.ThrowIfCancellationRequested()
            FOREACH character AS BYTE IN bytes
                _expanded:Enqueue(BasicKeyStroke{character})
            NEXT
            RETURN _expanded:Dequeue()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
