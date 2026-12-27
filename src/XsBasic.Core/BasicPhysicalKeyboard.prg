USING System
NAMESPACE XsBasic.Core

// Both Windows hosts route physical controls to the same keyboard queue.
// Print Screen may reach a host on make, break or both.
PUBLIC SEALED CLASS BasicPhysicalKeyboard
    PRIVATE INITONLY _keyboard AS BasicKeyboardQueue
    PRIVATE _printScreenHandled AS LOGIC
    PRIVATE _altValue AS INT
    PRIVATE _altDigits AS LOGIC
    PRIVATE _altCaptured AS LOGIC

    PUBLIC CONSTRUCTOR(keyboard AS BasicKeyboardQueue)
        _keyboard := keyboard
    END CONSTRUCTOR

    PUBLIC METHOD HandleControlKey(virtualKey AS INT, physical AS BasicKeyStroke) AS LOGIC
        VAR action := BasicKeyMap.ControlAction(virtualKey,physical:Modifiers)
        IF virtualKey == 0x2C
            VAR handled := _printScreenHandled
            IF physical:IsRelease
                _printScreenHandled := FALSE
            ELSEIF action:HasValue
                _printScreenHandled := TRUE
            ENDIF
            IF handled
                _keyboard:Post(physical)
                RETURN TRUE
            ENDIF
        ELSEIF physical:IsRelease
            RETURN FALSE
        ENDIF
        IF !action:HasValue
            RETURN FALSE
        ENDIF
        _keyboard:PostAction(action:Value)
        _keyboard:Post(physical)
        RETURN TRUE
    END METHOD

    // IBM-style decimal entry accumulates a byte from the physical keypad,
    // independent of the host's Unicode or OEM keyboard conversion.
    PUBLIC METHOD HandleAltCode(virtualKey AS INT, physical AS BasicKeyStroke, repetitions := 1 AS INT) AS LOGIC
        IF BasicKeyMap.IsAltKey(virtualKey)
            IF physical:IsRelease .AND. _altCaptured
                VAR value := (BYTE)_altValue
                VAR completed := _altDigits
                ClearAltCode()
                _altCaptured := FALSE
                _keyboard:Post(physical)
                IF completed .AND. value != 0
                    _keyboard:PostCharacter(value)
                ENDIF
                RETURN TRUE
            ENDIF
            RETURN FALSE
        ENDIF
        VAR digit := BasicKeyMap.NumericKeypadDigit(virtualKey,physical:ScanCode,(physical:TrapModifiers & 128) != 0)
        IF (physical:Modifiers & (BasicKeyMap.AltModifier | BasicKeyMap.ControlModifier)) == BasicKeyMap.AltModifier .AND. digit >= 0
            IF !physical:IsRelease
                FOR VAR index := 1 UPTO Math.Max(1,repetitions)
                    _altValue := (_altValue*10+digit) & 255
                NEXT
                _altDigits := TRUE
                _altCaptured := TRUE
            ENDIF
            // Keep the keypad's physical scan information. The eventual
            // character has scan code zero and is queued on Alt release.
            _keyboard:Post(physical)
            RETURN TRUE
        ENDIF
        IF !physical:IsRelease
            ClearAltCode()
        ENDIF
        RETURN FALSE
    END METHOD

    PRIVATE METHOD ClearAltCode() AS VOID
        _altValue := 0
        _altDigits := FALSE
    END METHOD

    PUBLIC METHOD Reset() AS VOID
        _printScreenHandled := FALSE
        ClearAltCode()
        _altCaptured := FALSE
    END METHOD
END CLASS
