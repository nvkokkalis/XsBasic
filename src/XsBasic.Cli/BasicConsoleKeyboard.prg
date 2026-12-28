USING System
USING System.Runtime.InteropServices
USING XsBasic.Core
NAMESPACE XsBasic.Cli

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicConsoleInputRecord
    PUBLIC EventType AS WORD
    PUBLIC Padding AS WORD
    PUBLIC KeyDown AS INT
    PUBLIC RepeatCount AS WORD
    PUBLIC VirtualKey AS WORD
    PUBLIC ScanCode AS WORD
    PUBLIC UnicodeCharacter AS WORD
    PUBLIC ControlState AS DWORD
END STRUCT

// Translate native console records into the same queue used by the desktop.
// The console source remains responsible for polling the Windows input handle.
INTERNAL SEALED CLASS BasicConsoleKeyboard IMPLEMENTS IDisposable
    INTERNAL PROPERTY Queue AS BasicKeyboardQueue AUTO GET := BasicKeyboardQueue{}
    PRIVATE INITONLY _physical AS BasicPhysicalKeyboard
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE _shiftMask AS BYTE

    INTERNAL CONSTRUCTOR(codePage := NULL AS BasicCodePage?)
        _codePage := codePage ?? BasicCodePage.Default
        _physical := BasicPhysicalKeyboard{Queue}
    END CONSTRUCTOR

    INTERNAL METHOD PostRecord(inputRecord AS BasicConsoleInputRecord) AS VOID
        IF inputRecord:EventType != 1
            RETURN
        ENDIF
        VAR state := inputRecord:ControlState
        VAR scan := (BYTE)(inputRecord:ScanCode & 255)
        IF scan == 0
            scan := BasicKeyMap.PhysicalScanCode(inputRecord:VirtualKey)
        ENDIF
        VAR down := inputRecord:KeyDown != 0
        IF scan == 0x2A .OR. scan == 0x36
            VAR shiftBit := (BYTE)IIF(scan == 0x2A,2,1)
            _shiftMask := (BYTE)IIF(down,_shiftMask | shiftBit,_shiftMask & (255 ~ shiftBit))
        ENDIF
        VAR modifiers := (BYTE)(IIF((state & 16) != 0,1,0) | IIF((state & 12) != 0,4,0) | IIF((state & 3) != 0,8,0))
        VAR flags := (BYTE)((modifiers & 12) | IIF((state & 16) != 0,IIF(_shiftMask == 0,3,_shiftMask),0) | IIF((state & 64) != 0,16,0) | IIF((state & 32) != 0,32,0) | IIF((state & 128) != 0,64,0) | IIF((state & 256) != 0,128,0))
        VAR metadata := BasicKeyStroke{0,scan,modifiers,0,flags,!down,TRUE}
        VAR repetitions := Math.Max(1,(INT)inputRecord:RepeatCount)
        IF _physical:HandleAltCode(inputRecord:VirtualKey,metadata,repetitions) .OR. _physical:HandleControlKey(inputRecord:VirtualKey,metadata)
            RETURN
        ENDIF
        IF !down
            Queue:Post(metadata)
            // Some console hosts deliver only the composed Unicode
            // character with the Alt release. Raw keypad records above
            // take precedence and consume any duplicate composition.
            IF BasicKeyMap.IsAltKey(inputRecord:VirtualKey) .AND. inputRecord:UnicodeCharacter != 0 .AND. (modifiers & BasicKeyMap.ControlModifier) == 0
                VAR composed := BasicKeyMap.CharacterKey((CHAR)inputRecord:UnicodeCharacter,0,0,_codePage)
                IF composed != NULL
                    Queue:Post(composed)
                ENDIF
            ENDIF
            RETURN
        ENDIF
        VAR translated := BasicKeyMap.FromKey(inputRecord:VirtualKey,(CHAR)inputRecord:UnicodeCharacter,modifiers,scan,_codePage)
        VAR key := translated?:WithPhysicalMetadata(flags) ?? metadata
        FOR VAR index := 1 UPTO repetitions
            PostKey(key,inputRecord:VirtualKey)
        NEXT
    END METHOD

    INTERNAL METHOD PostConsoleKey(key AS ConsoleKeyInfo) AS VOID
        VAR modifiers := (BYTE)(IIF((key:Modifiers & ConsoleModifiers.Shift) != 0,1,0) | IIF((key:Modifiers & ConsoleModifiers.Control) != 0,4,0) | IIF((key:Modifiers & ConsoleModifiers.Alt) != 0,8,0))
        VAR scan := BasicKeyMap.PhysicalScanCode((INT)key:Key)
        VAR metadata := BasicKeyStroke{0,scan,modifiers,0,modifiers,FALSE,TRUE}
        IF _physical:HandleControlKey((INT)key:Key,metadata)
            // Console.ReadKey supplies only make events.
            _physical:Reset()
            RETURN
        ENDIF
        VAR translated := BasicKeyMap.FromKey((INT)key:Key,key:KeyChar,modifiers,scan,_codePage)
        IF translated != NULL
            PostKey(translated,(INT)key:Key)
        ENDIF
    END METHOD

    PRIVATE METHOD PostKey(key AS BasicKeyStroke, virtualKey AS INT) AS VOID
        // In the physical line editor Ctrl+C is delivered as an input
        // record and must still cancel editing if the console was paused.
        IF virtualKey == 'C' .AND. key:CharacterCode == 3 .AND. (key:Modifiers & BasicKeyMap.ControlModifier) != 0
            Queue:PostInterrupt(key)
        ELSE
            Queue:Post(key)
        ENDIF
    END METHOD

    INTERNAL METHOD DiscardPending() AS VOID
        Queue:DiscardPending()
        _physical:Reset()
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Queue:Dispose()
    END METHOD
END CLASS
