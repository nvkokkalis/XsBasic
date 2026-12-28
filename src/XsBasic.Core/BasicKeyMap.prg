USING System
NAMESPACE XsBasic.Core

// IBM keyboard scan codes and GW-BASIC e-ASCII values are distinct.
// The host key numbers here are the virtual-key values also used by ConsoleKey.
PUBLIC STATIC CLASS BasicKeyMap
    PUBLIC CONST ShiftModifier := 1 AS BYTE
    PUBLIC CONST ControlModifier := 4 AS BYTE
    PUBLIC CONST AltModifier := 8 AS BYTE
    PRIVATE STATIC INITONLY KeypadScans := <BYTE>{0x52,0x4F,0x50,0x51,0x4B,0x4C,0x4D,0x47,0x48,0x49} AS BYTE[]

    PUBLIC STATIC METHOD IsAltKey(virtualKey AS INT) AS LOGIC
        RETURN virtualKey == 0x12 .OR. virtualKey == 0xA4 .OR. virtualKey == 0xA5
    END METHOD

    PUBLIC STATIC METHOD NumericKeypadDigit(virtualKey AS INT, scan AS BYTE, extended AS LOGIC) AS INT
        // Num Lock may change a keypad digit's virtual key to navigation.
        // The separate enhanced navigation keys have the extended bit.
        IF extended
            RETURN -1
        ENDIF
        IF virtualKey >= 0x60 .AND. virtualKey <= 0x69
            RETURN virtualKey-0x60
        ENDIF
        RETURN Array.IndexOf(KeypadScans,scan)
    END METHOD

    PUBLIC STATIC METHOD ControlAction(virtualKey AS INT, modifiers AS BYTE) AS BasicKeyboardAction?
        VAR controlled := (modifiers & ControlModifier) != 0
        IF virtualKey == 0x2C // Print Screen
            IF controlled
                RETURN BasicKeyboardAction.TogglePrinterEcho
            ELSEIF (modifiers & ShiftModifier) != 0
                RETURN BasicKeyboardAction.PrintScreen
            ENDIF
        ELSEIF virtualKey == 0x13 .AND. !controlled
            RETURN BasicKeyboardAction.Pause
        ELSEIF controlled .AND. (modifiers & AltModifier) == 0 .AND. (virtualKey == 0x90 .OR. virtualKey == 'S')
            RETURN BasicKeyboardAction.Pause
        ENDIF
        RETURN NULL
    END METHOD

    PUBLIC STATIC METHOD EditorCode(key AS BasicKeyStroke) AS INT
        IF !key:IsExtended
            RETURN key:CharacterCode
        ENDIF
        SWITCH (INT)key:ExtendedCode
        CASE 0x47 // Home
            RETURN 11
        CASE 0x48 // Up
            RETURN 30
        CASE 0x4B
        CASE 0x87 // Shift+Left
            RETURN 29
        CASE 0x4D
        CASE 0x88 // Shift+Right
            RETURN 28
        CASE 0x4F // End
            RETURN 14
        CASE 0x50 // Down
            RETURN 31
        CASE 0x52 // Insert
            RETURN 18
        CASE 0x53 // Delete
            RETURN 127
        CASE 0x73 // Ctrl+Left
            RETURN 2
        CASE 0x74 // Ctrl+Right
            RETURN 6
        CASE 0x75 // Ctrl+End
            RETURN 5
        CASE 0x77 // Ctrl+Home
            RETURN 12
        END SWITCH
        RETURN -1
    END METHOD

    PUBLIC STATIC METHOD FromKey(virtualKey AS INT, character AS CHAR, modifiers AS BYTE, scanCode AS BYTE, codePage := NULL AS BasicCodePage?) AS BasicKeyStroke?
        VAR shifted := (modifiers & ShiftModifier) != 0
        VAR controlled := (modifiers & ControlModifier) != 0
        VAR alternate := (modifiers & AltModifier) != 0
        VAR physical := IIF(scanCode == 0,PhysicalScanCode(virtualKey),scanCode)
        IF controlled .AND. alternate
            // AltGr may produce a printable character on international layouts.
            RETURN IIF(character >= (CHAR)32,CharacterKey(character,physical,modifiers,codePage),NULL)
        ENDIF
        IF virtualKey >= 0x70 .AND. virtualKey <= 0x79
            VAR offset := IIF(alternate,45,IIF(controlled,35,IIF(shifted,25,0)))
            RETURN ExtendedKey(physical,modifiers,59+virtualKey-0x70+offset)
        ENDIF
        VAR navigation := NavigationCode(virtualKey,shifted,controlled,alternate)
        IF navigation != 0
            RETURN ExtendedKey(physical,modifiers,navigation)
        ENDIF
        IF alternate
            VAR extended := AltCode(virtualKey,physical)
            RETURN IIF(extended == 0,NULL,ExtendedKey(physical,modifiers,extended))
        ENDIF
        SWITCH virtualKey
        CASE 8 // Backspace
            RETURN BasicKeyStroke{(BYTE)IIF(controlled,127,8),physical,modifiers,0}
        CASE 9 // Tab
            IF controlled .OR. shifted
                RETURN ExtendedKey(physical,modifiers,IIF(controlled,0x8D,0x0F))
            ENDIF
            RETURN BasicKeyStroke{9,physical,modifiers,0}
        CASE 13 // Enter
            RETURN BasicKeyStroke{(BYTE)IIF(controlled,10,13),physical,modifiers,0}
        CASE 27 // Esc
            RETURN BasicKeyStroke{27,physical,modifiers,0}
        END SWITCH
        IF controlled
            IF virtualKey >= 'A' .AND. virtualKey <= 'Z'
                RETURN BasicKeyStroke{(BYTE)(virtualKey-'A'+1),physical,modifiers,0}
            ENDIF
            SWITCH virtualKey
            CASE 0x32 // Ctrl+2
                RETURN ExtendedKey(physical,modifiers,3)
            CASE 0x36 // Ctrl+6
                RETURN BasicKeyStroke{30,physical,modifiers,0}
            CASE 0xBD // Ctrl+-
                RETURN BasicKeyStroke{31,physical,modifiers,0}
            CASE 0xDB // Ctrl+[
                RETURN BasicKeyStroke{27,physical,modifiers,0}
            CASE 0xDC // Ctrl+backslash
            CASE 0xBF // Ctrl+slash, editor right alias
                RETURN BasicKeyStroke{28,physical,modifiers,0}
            CASE 0xDD // Ctrl+]
                RETURN BasicKeyStroke{29,physical,modifiers,0}
            CASE 0x20
                RETURN BasicKeyStroke{32,physical,modifiers,0}
            END SWITCH
            RETURN NULL
        ENDIF
        RETURN IIF(character == (CHAR)0,NULL,CharacterKey(character,physical,modifiers,codePage))
    END METHOD

    PUBLIC STATIC METHOD CharacterKey(character AS CHAR, scanCode AS BYTE, modifiers AS BYTE, codePage := NULL AS BasicCodePage?) AS BasicKeyStroke?
        TRY
            VAR bytes := (codePage ?? BasicCodePage.Default):Encode(character:ToString())
            RETURN BasicKeyStroke{bytes[0],scanCode,modifiers,0}
        CATCH AS BasicRuntimeException
            RETURN NULL
        END TRY
    END METHOD

    PRIVATE STATIC METHOD ExtendedKey(physical AS BYTE, modifiers AS BYTE, code AS INT) AS BasicKeyStroke
        RETURN BasicKeyStroke{0,physical,modifiers,(BYTE)code}
    END METHOD

    PRIVATE STATIC METHOD NavigationCode(key AS INT, shifted AS LOGIC, controlled AS LOGIC, alternate AS LOGIC) AS INT
        IF alternate
            RETURN 0
        ENDIF
        SWITCH key
        CASE 0x24 // Home
            RETURN IIF(controlled,0x77,0x47)
        CASE 0x23 // End
            RETURN IIF(controlled,0x75,0x4F)
        CASE 0x21 // Page Up
            RETURN IIF(controlled,0x84,0x49)
        CASE 0x22 // Page Down
            RETURN IIF(controlled,0x76,0x51)
        CASE 0x25 // Left
            RETURN IIF(controlled,0x73,IIF(shifted,0x87,0x4B))
        CASE 0x27 // Right
            RETURN IIF(controlled,0x74,IIF(shifted,0x88,0x4D))
        CASE 0x26 // Up
            RETURN IIF(controlled,0,0x48)
        CASE 0x28 // Down
            RETURN IIF(controlled,0,0x50)
        CASE 0x2D // Insert
            RETURN IIF(controlled,0,0x52)
        CASE 0x2E // Delete
            RETURN IIF(controlled,0,0x53)
        END SWITCH
        RETURN 0
    END METHOD

    PRIVATE STATIC METHOD AltCode(key AS INT, physical AS BYTE) AS INT
        IF key >= 'A' .AND. key <= 'Z'
            RETURN physical
        ENDIF
        IF key >= '1' .AND. key <= '9'
            RETURN 0x78+key-'1'
        ENDIF
        SWITCH key
        CASE '0'
            RETURN 0x81
        CASE 0xBD
            RETURN 0x82
        CASE 0xBB
            RETURN 0x83
        CASE 8
            RETURN 0x8C
        CASE 9
            RETURN 0x8E
        CASE 13
            RETURN 0x8F
        CASE 32
            RETURN 32
        END SWITCH
        RETURN 0
    END METHOD

    PUBLIC STATIC METHOD PhysicalScanCode(key AS INT) AS BYTE
        IF key >= 0x60 .AND. key <= 0x69
            RETURN KeypadScans[key-0x60]
        ENDIF
        IF IsAltKey(key)
            RETURN 0x38
        ENDIF
        IF key >= 0x70 .AND. key <= 0x79
            RETURN (BYTE)(59+key-0x70)
        ENDIF
        IF key >= '1' .AND. key <= '9'
            RETURN (BYTE)(2+key-'1')
        ENDIF
        IF key >= 'A' .AND. key <= 'Z'
            VAR offset := "QWERTYUIOP":IndexOf((CHAR)key)
            IF offset >= 0
                RETURN (BYTE)(16+offset)
            ENDIF
            offset := "ASDFGHJKL":IndexOf((CHAR)key)
            IF offset >= 0
                RETURN (BYTE)(30+offset)
            ENDIF
            RETURN (BYTE)(44+"ZXCVBNM":IndexOf((CHAR)key))
        ENDIF
        VAR navigation := NavigationCode(key,FALSE,FALSE,FALSE)
        IF navigation != 0
            RETURN (BYTE)navigation
        ENDIF
        SWITCH key
        CASE 0x13 // Pause
        CASE 0x90 // Num Lock
            RETURN 0x45
        CASE 0x2C // Print Screen
            RETURN 0x37
        CASE '0'
            RETURN 11
        CASE 8
            RETURN 14
        CASE 9
            RETURN 15
        CASE 13
            RETURN 28
        CASE 27
            RETURN 1
        CASE 32
            RETURN 57
        CASE 0xBD
            RETURN 12
        CASE 0xBB
            RETURN 13
        CASE 0xDB
            RETURN 26
        CASE 0xDD
            RETURN 27
        CASE 0xBA
            RETURN 39
        CASE 0xDE
            RETURN 40
        CASE 0xC0
            RETURN 41
        CASE 0xDC
            RETURN 43
        CASE 0xBC
            RETURN 51
        CASE 0xBE
            RETURN 52
        CASE 0xBF
            RETURN 53
        END SWITCH
        RETURN 0
    END METHOD
END CLASS
