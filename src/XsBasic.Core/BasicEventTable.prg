USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicTrapMode
    Off
    On
    Stopped
END ENUM

INTERNAL SEALED CLASS BasicEventSlot
    INTERNAL PROPERTY HandlerLine AS INT AUTO GET SET
    INTERNAL PROPERTY Enabled AS LOGIC AUTO GET SET
    INTERNAL PROPERTY Stopped AS LOGIC AUTO GET SET
    INTERNAL PROPERTY Pending AS LOGIC AUTO GET SET
    INTERNAL PROPERTY Configured AS LOGIC => Enabled .AND. HandlerLine != 0
END CLASS

// BIMISC INITRP/GOTRP and GWSTS EVTRP use ON, STOP and REQUEST bits.
// Preserve the original table's PEN, KEY, COM and STRIG priority order.
// The later ON ERROR reference specifies KEY, TIMER, PLAY after RESUME.
INTERNAL SEALED CLASS BasicEventTable
    INTERNAL CONST PenSlot := 0 AS INT
    INTERNAL CONST FirstKey := 1 AS INT
    INTERNAL CONST FirstCom := 21 AS INT
    INTERNAL CONST FirstTrigger := 23 AS INT
    INTERNAL CONST TimerSlot := 27 AS INT
    INTERNAL CONST PlaySlot := 28 AS INT
    PRIVATE INITONLY _slots := BasicEventSlot[]{29} AS BasicEventSlot[]
    PRIVATE INITONLY _keyScans := BYTE[]{6} AS BYTE[]
    PRIVATE INITONLY _keyModifiers := BYTE[]{6} AS BYTE[]
    PRIVATE INITONLY _source AS TimeProvider
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE INITONLY _started AS INT64
    PRIVATE INITONLY _breakGate := OBJECT{} AS OBJECT
    PRIVATE _breakMasks := BYTE[]{0} AS BYTE[]
    PRIVATE _timerInterval AS INT64
    PRIVATE _timerDeadline AS INT64
    PRIVATE _playThreshold AS INT

    INTERNAL CONSTRUCTOR(source AS TimeProvider, codePage := NULL AS BasicCodePage?)
        _source := source
        _codePage := codePage ?? BasicCodePage.Default
        _started := source:GetTimestamp()
        FOR VAR index := 0 UPTO _slots:Length-1
            _slots[index] := BasicEventSlot{}
        NEXT
    END CONSTRUCTOR

    PRIVATE PROPERTY ElapsedTicks AS INT64 => _source:GetElapsedTime(_started,_source:GetTimestamp()):Ticks

    INTERNAL METHOD Reset() AS VOID
        FOREACH slot AS BasicEventSlot IN _slots
            slot:HandlerLine := 0
            slot:Enabled := FALSE
            slot:Stopped := FALSE
            slot:Pending := FALSE
        NEXT
        _timerInterval := 0
        _timerDeadline := 0
        _playThreshold := 0
        PublishBreakMasks()
    END METHOD

    INTERNAL METHOD SetHandler(index AS INT, lineNumber AS INT) AS VOID
        VAR slot := _slots[index]
        slot:HandlerLine := lineNumber
        IF lineNumber == 0
            SetSwitch(index,BasicTrapMode.Off)
        ENDIF
        PublishBreakMasks()
    END METHOD

    INTERNAL METHOD SetTimer(seconds AS REAL8) AS VOID
        IF seconds < 1 .OR. seconds > 86400
            THROW BasicRuntimeException{5}
        ENDIF
        _timerInterval := TimeSpan.FromSeconds(seconds):Ticks
        _timerDeadline := ElapsedTicks+_timerInterval
        _slots[TimerSlot]:Pending := FALSE
    END METHOD

    INTERNAL METHOD SetPlayThreshold(notes AS INT) AS VOID
        IF notes < 1 .OR. notes > 32
            THROW BasicRuntimeException{5}
        ENDIF
        _playThreshold := notes
        _slots[PlaySlot]:Pending := FALSE
    END METHOD

    INTERNAL METHOD SetSwitch(index AS INT, mode AS BasicTrapMode) AS VOID
        VAR slot := _slots[index]
        SWITCH mode
        CASE BasicTrapMode.Off
            slot:Enabled := FALSE
            slot:Stopped := FALSE
            slot:Pending := FALSE
        CASE BasicTrapMode.On
            IF index == TimerSlot .AND. !slot:Enabled
                _timerDeadline := ElapsedTicks+_timerInterval
            ENDIF
            slot:Enabled := TRUE
            slot:Stopped := FALSE
        CASE BasicTrapMode.Stopped
            slot:Stopped := TRUE
        END SWITCH
        IF index >= FirstKey .AND. index < FirstCom
            PublishBreakMasks()
        ENDIF
    END METHOD

    INTERNAL METHOD SetKeySwitch(number AS INT, mode AS BasicTrapMode) AS VOID
        IF number < 0 .OR. number > 20
            THROW BasicRuntimeException{5}
        ENDIF
        IF number == 0
            FOR VAR index := 1 UPTO 20
                SetSwitch(index,mode)
            NEXT
        ELSE
            SetSwitch(number,mode)
        ENDIF
    END METHOD

    INTERNAL METHOD DefineKey(number AS INT, definition AS STRING) AS VOID
        IF number < 1 .OR. number > 255
            THROW BasicRuntimeException{5}
        ENDIF
        VAR bytes := _codePage:Encode(definition)
        IF bytes:Length > 2
            THROW BasicRuntimeException{5}
        ENDIF
        IF number < 15 .OR. number > 20
            RETURN
        ENDIF
        VAR scan := IIF(bytes:Length == 2,bytes[1],(BYTE)0)
        // The predefined function and cursor keys retain their trap slots.
        IF (scan >= 59 .AND. scan <= 68) .OR. scan == 72 .OR. scan == 75 .OR. scan == 77 .OR. scan == 80
            RETURN
        ENDIF
        _keyScans[number-15] := scan
        _keyModifiers[number-15] := IIF(bytes:Length > 0,bytes[0],(BYTE)0)
        PublishBreakMasks()
    END METHOD

    PRIVATE STATIC METHOD ModifiersMatch(expected AS BYTE, actual AS BYTE) AS LOGIC
        IF (expected & 236) != (actual & 236)
            RETURN FALSE
        ENDIF
        VAR shift := expected & 3
        RETURN IIF(shift == 3,(actual & 3) != 0,shift == (actual & 3))
    END METHOD

    INTERNAL METHOD HandleKey(key AS BasicKeyStroke) AS LOGIC
        LOCAL number := 0 AS INT
        IF key:ExtendedCode >= 59 .AND. key:ExtendedCode <= 68
            number := key:ExtendedCode-58
        ELSE
            SWITCH (INT)key:ExtendedCode
            CASE 72
                number := 11
            CASE 75
                number := 12
            CASE 77
                number := 13
            CASE 80
                number := 14
            END SWITCH
        ENDIF
        IF number != 0
            RETURN Request(number)
        ENDIF
        IF key:ScanCode != 0
            FOR VAR index := 0 UPTO _keyScans:Length-1
                IF _keyScans[index] == key:ScanCode .AND. ModifiersMatch(_keyModifiers[index],key:TrapModifiers) .AND. Request(index+15)
                    RETURN TRUE
                ENDIF
            NEXT
        ENDIF
        RETURN FALSE
    END METHOD

    // The host may check the explicitly defined Ctrl+Break trap without
    // touching the running interpreter's mutable event flags.
    PRIVATE METHOD PublishBreakMasks() AS VOID
        VAR masks := List<BYTE>{}
        FOR VAR index := 0 UPTO _keyScans:Length-1
            IF _keyScans[index] == 70 .AND. _slots[index+15]:Configured
                masks:Add(_keyModifiers[index])
            ENDIF
        NEXT
        Monitor.Enter(_breakGate)
        TRY
            _breakMasks := masks:ToArray()
        FINALLY
            Monitor.Exit(_breakGate)
        END TRY
    END METHOD

    INTERNAL METHOD CanTrapBreak(modifiers AS BYTE) AS LOGIC
        Monitor.Enter(_breakGate)
        TRY
            FOREACH mask AS BYTE IN _breakMasks
                IF ModifiersMatch(mask,modifiers)
                    RETURN TRUE
                ENDIF
            NEXT
            RETURN FALSE
        FINALLY
            Monitor.Exit(_breakGate)
        END TRY
    END METHOD

    PRIVATE METHOD Request(index AS INT) AS LOGIC
        VAR slot := _slots[index]
        IF !slot:Configured
            RETURN FALSE
        ENDIF
        slot:Pending := TRUE
        RETURN TRUE
    END METHOD

    INTERNAL METHOD TakeRequest(index AS INT) AS LOGIC
        // GWSTS TSTCEV returns and clears T_REQ even when a trap is
        // suspended. PEN(0) and the latched STRIG functions use it.
        VAR slot := _slots[index]
        VAR pending := slot:Pending
        slot:Pending := FALSE
        RETURN pending
    END METHOD

    INTERNAL METHOD NotifyPlay(previous AS INT, current AS INT) AS VOID
        IF previous == _playThreshold .AND. current < previous
            Request(PlaySlot)
        ENDIF
    END METHOD

    INTERNAL METHOD Poll(runtime AS BasicRuntime, cancellation AS CancellationToken) AS VOID
        runtime:Terminal:Keyboard:PollGuestKeys(cancellation)
        runtime:Terminal:Keyboard:PollPhysicalKeys(cancellation)
        VAR peripherals := runtime:Peripherals
        peripherals:PollInput()
        peripherals:Sound:Advance()
        IF _slots[PenSlot]:Configured .AND. peripherals:Input:TakePenHit()
            Request(PenSlot)
        ENDIF
        FOR VAR number := 1 UPTO 2
            VAR index := FirstCom+number-1
            IF _slots[index]:Configured
                VAR connection := peripherals:Serial:Connection(number)
                IF connection != NULL .AND. connection:AvailableBytes > 0
                    Request(index)
                ENDIF
            ENDIF
        NEXT
        FOR VAR button := 0 UPTO 3
            IF _slots[FirstTrigger+button]:Configured .AND. peripherals:Input:TakeTriggerHit(button)
                Request(FirstTrigger+button)
            ENDIF
        NEXT
        IF _slots[TimerSlot]:Configured .AND. _timerInterval > 0
            VAR now := ElapsedTicks
            IF now >= _timerDeadline
                Request(TimerSlot)
                _timerDeadline += ((now-_timerDeadline)/_timerInterval+1)*_timerInterval
            ENDIF
        ENDIF
    END METHOD

    INTERNAL METHOD NextHandler() AS INT
        FOR VAR index := 0 UPTO _slots:Length-1
            VAR slot := _slots[index]
            IF slot:Configured .AND. !slot:Stopped .AND. slot:Pending
                RETURN index
            ENDIF
        NEXT
        RETURN -1
    END METHOD

    INTERNAL METHOD HandlerLine(index AS INT) AS INT
        RETURN _slots[index]:HandlerLine
    END METHOD

    INTERNAL METHOD EnterHandler(index AS INT) AS VOID
        _slots[index]:Pending := FALSE
        _slots[index]:Stopped := TRUE
    END METHOD

    INTERNAL METHOD ReturnFromHandler(index AS INT) AS VOID
        IF _slots[index]:Enabled
            _slots[index]:Stopped := FALSE
        ENDIF
    END METHOD

    INTERNAL METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS VOID
        FOREACH slot AS BasicEventSlot IN _slots
            IF slot:HandlerLine != 0
                VAR mapped := map(BasicAddress{slot:HandlerLine,0})
                IF mapped == NULL
                    slot:HandlerLine := 0
                    slot:Enabled := FALSE
                    slot:Pending := FALSE
                ELSE
                    slot:HandlerLine := mapped:LineNumber
                ENDIF
            ENDIF
        NEXT
        PublishBreakMasks()
    END METHOD
END CLASS
