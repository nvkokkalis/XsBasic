USING System
USING System.Collections.Concurrent
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicKeyStroke
    PUBLIC PROPERTY CharacterCode AS BYTE AUTO GET
    PUBLIC PROPERTY ScanCode AS BYTE AUTO GET
    PUBLIC PROPERTY Modifiers AS BYTE AUTO GET

    PUBLIC CONSTRUCTOR(characterCode AS BYTE)
        SELF(characterCode,0,0)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(characterCode AS BYTE, scanCode AS BYTE, modifiers AS BYTE)
        SELF:CharacterCode := characterCode
        SELF:ScanCode := scanCode
        SELF:Modifiers := modifiers
    END CONSTRUCTOR
END CLASS

// A host posts keys without waiting. The interpreter is the sole consumer.
PUBLIC SEALED CLASS BasicKeyboardQueue IMPLEMENTS IDisposable
    PRIVATE INITONLY _keys := BlockingCollection<BasicKeyStroke>{} AS BlockingCollection<BasicKeyStroke>

    PUBLIC METHOD Post(key AS BasicKeyStroke) AS LOGIC
        TRY
            RETURN _keys:TryAdd(key)
        CATCH AS InvalidOperationException
            RETURN FALSE
        END TRY
    END METHOD

    PUBLIC METHOD PostCharacter(characterCode AS BYTE) AS LOGIC
        RETURN Post(BasicKeyStroke{characterCode})
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        TRY
            RETURN _keys:Take(cancellation)
        CATCH AS InvalidOperationException
            RETURN NULL
        END TRY
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        DO WHILE _keys:TryTake(OUT NULL)
            NOP
        ENDDO
    END METHOD

    PUBLIC METHOD Complete() AS VOID
        _keys:CompleteAdding()
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        _keys:Dispose()
    END METHOD
END CLASS
