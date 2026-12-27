USING System
USING System.IO
USING System.Threading
USING XsBasic.Core
USING XsBasic.Cli

FUNCTION Start(args AS STRING[]) AS INT
    TRY
        VAR options := BasicHostOptions{args,!Console.IsInputRedirected .AND. !Console.IsOutputRedirected}
        USING VAR printerStream := options:OpenPrinterStream()
        VAR printers := BasicPrinters{printerStream}
        USING VAR consoleKeys := IIF(Console.IsInputRedirected,BasicConsoleKeySource.OpenAttached(),BasicConsoleKeySource{})
        USING VAR screenOutput := IIF(Console.IsOutputRedirected,BasicAttachedConsole.OpenScreen(),NULL)
        VAR terminal := BasicTextTerminal{Console.In,Console.Out,options:VideoProfile,consoleKeys,Console.IsInputRedirected,screenOutput}
        IF options:ProgramPath != NULL
            USING VAR session := BasicSession{terminal,printers,options:DoubleMath,options:SessionOptions}
            USING VAR cancellation := CancellationTokenSource{}
            LOCAL cancelHandler AS ConsoleCancelEventHandler
            cancelHandler := { sender,eventArgs =>
                eventArgs:Cancel := TRUE
                IF eventArgs:SpecialKey == ConsoleSpecialKey.ControlBreak .AND. consoleKeys != NULL
                    VAR key := consoleKeys:BreakStroke()
                    IF session:CanTrapBreak(key:TrapModifiers)
                        consoleKeys:PostHostKey(key)
                        RETURN
                    ENDIF
                ENDIF
                cancellation:Cancel()
            }
            Console.CancelKeyPress += cancelHandler
            TRY
                RETURN IIF(session:RunFile(options:ProgramPath,cancellation:Token),0,1)
            FINALLY
                Console.CancelKeyPress -= cancelHandler
            END TRY
        ENDIF
        USING VAR runner := BasicInteractiveRunner{terminal,printers,options:DoubleMath,options:SessionOptions}
        LOCAL breakHandler AS ConsoleCancelEventHandler
        breakHandler := { sender, eventArgs =>
            eventArgs:Cancel := TRUE
            IF eventArgs:SpecialKey == ConsoleSpecialKey.ControlBreak .AND. consoleKeys != NULL
                VAR key := consoleKeys:BreakStroke()
                IF runner:CanTrapBreak(key:TrapModifiers)
                    consoleKeys:PostHostKey(key)
                    RETURN
                ENDIF
            ENDIF
            runner:RequestBreak()
        }
        IF consoleKeys != NULL
            Console.CancelKeyPress += breakHandler
        ENDIF
        TRY
            runner:Run(NULL,CancellationToken.None)
        FINALLY
            IF consoleKeys != NULL
                Console.CancelKeyPress -= breakHandler
            ENDIF
        END TRY
        RETURN 0
    CATCH ex AS ArgumentException
        Console.Error:WriteLine(ex:Message)
    CATCH ex AS IOException
        Console.Error:WriteLine(ex:Message)
    CATCH ex AS UnauthorizedAccessException
        Console.Error:WriteLine(ex:Message)
    END TRY
    RETURN 1
END FUNCTION
