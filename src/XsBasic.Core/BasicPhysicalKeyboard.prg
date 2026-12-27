USING System
NAMESPACE XsBasic.Core

// Both Windows hosts route physical controls to the same keyboard queue.
// Print Screen may reach a host on make, break or both.
PUBLIC SEALED CLASS BasicPhysicalKeyboard
    PRIVATE INITONLY _keyboard AS BasicKeyboardQueue
    PRIVATE _printScreenHandled AS LOGIC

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

    PUBLIC METHOD Reset() AS VOID
        _printScreenHandled := FALSE
    END METHOD
END CLASS
