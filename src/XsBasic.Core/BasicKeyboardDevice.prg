USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// The same logical keystrokes feed the editor and both keyboard functions.
INTERNAL SEALED CLASS BasicKeyboardDevice
    PRIVATE INITONLY _source AS IBasicKeySource
    PRIVATE INITONLY _actionSource AS IBasicKeyboardActionSource?
    PRIVATE INITONLY _expanded := Queue<BasicKeyStroke>{} AS Queue<BasicKeyStroke>
    PRIVATE INITONLY _pending := BasicKeyboardBuffer{} AS BasicKeyboardBuffer
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE _biosFlags AS BYTE
    PRIVATE _biosSecondaryFlags AS BYTE
    PUBLIC PROPERTY FunctionKeys AS BasicFunctionKeys AUTO GET
    INTERNAL PROPERTY CodePage AS BasicCodePage AUTO GET
    PUBLIC PROPERTY ActionHandler AS Action<BasicKeyboardAction>? AUTO GET SET
    INTERNAL PROPERTY TrapKey AS Func<BasicKeyStroke,LOGIC>? AUTO GET SET
    INTERNAL PROPERTY LastScanCode AS BYTE AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(source AS IBasicKeySource, codePage := NULL AS BasicCodePage?)
        _source := source
        _actionSource := source ASTYPE IBasicKeyboardActionSource
        SELF:CodePage := codePage ?? BasicCodePage.Default
        FunctionKeys := BasicFunctionKeys{SELF:CodePage}
    END CONSTRUCTOR

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        DO WHILE TRUE
            WaitUntilReady(cancellation)
            PollGuestKeys(cancellation)
            VAR pending := TakeExpanded(cancellation)
            IF pending != NULL
                RETURN pending
            ENDIF
            LOCAL key AS BasicKeyStroke?
            IF !_pending:TryDequeue(OUT key)
                VAR raw := _source:Read(cancellation)
                IF raw == NULL
                    RETURN NULL
                ENDIF
                key := TakeObserved(raw)
            ENDIF
            IF key == NULL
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
                RETURN ExpandBytes(CodePage:Encode(shortcut),cancellation)
            ENDIF
        ENDIF
        RETURN key
    END METHOD

    PUBLIC METHOD Inkey(cancellation AS CancellationToken) AS STRING
        LOCAL key AS BasicKeyStroke?
        DO WHILE TRUE
            WaitUntilReady(cancellation)
            PollGuestKeys(cancellation)
            key := TakeExpanded(cancellation)
            IF key == NULL
                _pending:TryDequeue(OUT key)
            ENDIF
            IF key != NULL
                EXIT
            ENDIF
            VAR raw := _source:TryRead()
            IF raw == NULL
                RETURN ""
            ENDIF
            key := TakeObserved(raw)
            IF key != NULL
                EXIT
            ENDIF
        ENDDO
        key := Expand(key,cancellation)
        IF key == NULL
            RETURN ""
        ENDIF
        // GIOKYB INKEY/INKMAP returns a single byte or NUL and e-ASCII code.
        RETURN CodePage:Decode(IIF(key:IsExtended,<BYTE>{0,key:ExtendedCode},<BYTE>{key:CharacterCode}))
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
        RETURN CodePage:Decode(bytes)
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        _source:WaitUntilReady(cancellation)
        IF _actionSource != NULL
            DO WHILE _actionSource:TryReadAction(OUT VAR action)
                cancellation.ThrowIfCancellationRequested()
                ActionHandler?:Invoke(action)
            ENDDO
        ENDIF
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        Monitor.Enter(_gate)
        TRY
            _expanded:Clear()
            _pending:Clear()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
        _source:DiscardPending()
    END METHOD

    INTERNAL METHOD PollGuestKeys(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        // Check completed guest input at statement boundaries or when
        // reading a logical key. BIOS byte access itself may be part of
        // a BLOAD that is still replacing the ring's words and pointers.
        _pending:TrapGuestKeys(TrapKey)
    END METHOD

    INTERNAL METHOD PollPhysicalKeys(cancellation AS CancellationToken, applyTrap := TRUE AS LOGIC) AS VOID
        // Redirected BASIC input is also the command/INPUT stream. Leave
        // those bytes to their normal consumer.
        IF _source IS BasicStreamKeySource
            RETURN
        ENDIF
        WaitUntilReady(cancellation)
        DO WHILE _pending:Count < 256
            cancellation.ThrowIfCancellationRequested()
            VAR raw := _source:TryRead()
            IF raw == NULL
                RETURN
            ENDIF
            VAR key := Observe(raw,applyTrap)
            IF key != NULL
                cancellation.ThrowIfCancellationRequested()
                _pending:Enqueue(key)
            ENDIF
        ENDDO
    END METHOD

    INTERNAL METHOD ReadBiosKey(blocking AS LOGIC, consume AS LOGIC, cancellation AS CancellationToken) AS BasicKeyStroke?
        // Firmware reads scan/character words directly from the ring.
        // Function-key macros and BASIC KEY traps belong to the language.
        DO WHILE TRUE
            WaitUntilReady(cancellation)
            PollPhysicalKeys(cancellation,FALSE)
            LOCAL key AS BasicKeyStroke?
            IF consume
                IF _pending:TryDequeue(OUT key)
                    RETURN key
                ENDIF
            ELSEIF _pending:TryPeek(OUT key)
                RETURN key
            ENDIF
            LOCAL raw AS BasicKeyStroke?
            IF blocking
                raw := _source:Read(cancellation)
            ELSE
                raw := _source:TryRead()
            ENDIF
            IF raw == NULL
                RETURN NULL
            ENDIF
            key := Observe(raw,FALSE)
            IF key == NULL
                LOOP
            ENDIF
            IF !consume
                _pending:Enqueue(key)
            ENDIF
            RETURN key
        ENDDO
    END METHOD

    INTERNAL METHOD ReadBiosModifiers(cancellation AS CancellationToken) AS BYTE
        PollPhysicalKeys(cancellation,FALSE)
        RETURN _biosFlags
    END METHOD

    PRIVATE METHOD TakeObserved(raw AS BasicKeyStroke) AS BasicKeyStroke?
        VAR key := Observe(raw)
        IF key == NULL .OR. _source IS BasicStreamKeySource
            RETURN key
        ENDIF
        _pending:Enqueue(key)
        _pending:TryDequeue(OUT key)
        RETURN key
    END METHOD

    INTERNAL METHOD ReadScanCode(cancellation AS CancellationToken) AS BYTE
        PollPhysicalKeys(cancellation)
        RETURN LastScanCode
    END METHOD

    INTERNAL METHOD TryReadBiosByte(address AS INT, cancellation AS CancellationToken, value OUT BYTE) AS LOGIC
        value := 0
        IF BasicKeyboardBuffer.ContainsAddress(address)
            PollPhysicalKeys(cancellation)
            value := _pending:ReadBiosByte(address)
        ELSEIF address == 0x417 .OR. address == 0x418
            PollPhysicalKeys(cancellation)
            value := IIF(address == 0x417,_biosFlags,_biosSecondaryFlags)
        ELSE
            RETURN FALSE
        ENDIF
        RETURN TRUE
    END METHOD

    INTERNAL METHOD TryWriteBiosByte(address AS INT, value AS BYTE, cancellation AS CancellationToken) AS LOGIC
        IF BasicKeyboardBuffer.ContainsAddress(address)
            PollPhysicalKeys(cancellation)
            _pending:WriteBiosByte(address,value)
        ELSEIF address == 0x417 .OR. address == 0x418
            PollPhysicalKeys(cancellation)
            IF address == 0x417
                _biosFlags := value
            ELSE
                _biosSecondaryFlags := value
            ENDIF
        ELSE
            RETURN FALSE
        ENDIF
        RETURN TRUE
    END METHOD

    PRIVATE METHOD Observe(key AS BasicKeyStroke, applyTrap := TRUE AS LOGIC) AS BasicKeyStroke?
        IF key:IsWakeup
            RETURN NULL
        ENDIF
        IF key:ScanCode != 0
            LastScanCode := (BYTE)(key:ScanCode | IIF(key:IsRelease,128,0))
            UpdateBiosFlags(key)
        ENDIF
        IF key:IsRelease
            RETURN NULL
        ENDIF
        IF applyTrap .AND. TrapKey != NULL .AND. TrapKey:Invoke(key)
            RETURN NULL
        ENDIF
        RETURN IIF(key:IsPhysicalOnly,NULL,key)
    END METHOD

    PRIVATE METHOD UpdateBiosFlags(key AS BasicKeyStroke) AS VOID
        // The enhanced-key bit belongs to KEY trap definitions. BIOS bit 7
        // instead records insert mode, with depressed lock keys in byte 18h.
        _biosFlags := (BYTE)((_biosFlags & 128) | (key:TrapModifiers & 127))
        LOCAL mask := 0 AS INT
        SWITCH (INT)key:ScanCode
        CASE 0x1D
            mask := IIF((key:TrapModifiers & 128) == 0,1,0)
        CASE 0x38
            mask := IIF((key:TrapModifiers & 128) == 0,2,0)
        CASE 0x46
            mask := 16
        CASE 0x45
            mask := 32
        CASE 0x3A
            mask := 64
        CASE 0x52
            mask := 128
            IF !key:IsRelease .AND. (_biosSecondaryFlags & mask) == 0
                _biosFlags := (BYTE)(_biosFlags ~ 128)
            ENDIF
        END SWITCH
        IF key:IsRelease
            _biosSecondaryFlags := (BYTE)(_biosSecondaryFlags & (255 ~ mask))
        ELSE
            _biosSecondaryFlags := (BYTE)(_biosSecondaryFlags | mask)
        ENDIF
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
