USING System
USING System.Threading
USING XsBasic.Core
NAMESPACE XsBasic.Cli

// Raw reads use the console keyboard, while direct line entry retains the
// operating system's console editing and echo.
INTERNAL SEALED CLASS BasicConsoleKeySource IMPLEMENTS IBasicKeySource
    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        IF !Console.KeyAvailable
            RETURN NULL
        ENDIF
        VAR key := Console.ReadKey(TRUE)
        VAR flags := (BYTE)(IIF((key:Modifiers & ConsoleModifiers.Shift) != 0,1,0) | IIF((key:Modifiers & ConsoleModifiers.Control) != 0,4,0) | IIF((key:Modifiers & ConsoleModifiers.Alt) != 0,8,0))
        RETURN BasicKeyMap.FromKey((INT)key:Key,key:KeyChar,flags,0)
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            VAR key := TryRead()
            IF key != NULL
                RETURN key
            ENDIF
            cancellation:WaitHandle:WaitOne(15)
        ENDDO
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        DO WHILE Console.KeyAvailable
            Console.ReadKey(TRUE)
        ENDDO
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
    END METHOD
END CLASS
