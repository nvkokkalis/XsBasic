USING System
USING System.Threading
NAMESPACE XsBasic.Core

// The same logical keystrokes feed the editor and both keyboard functions.
INTERNAL SEALED CLASS BasicKeyboardDevice
    PRIVATE INITONLY _source AS IBasicKeySource

    PUBLIC CONSTRUCTOR(source AS IBasicKeySource)
        _source := source
    END CONSTRUCTOR

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        RETURN _source:Read(cancellation)
    END METHOD

    PUBLIC METHOD Inkey(cancellation AS CancellationToken) AS STRING
        WaitUntilReady(cancellation)
        VAR key := _source:TryRead()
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
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        _source:DiscardPending()
    END METHOD
END CLASS
