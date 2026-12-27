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
        VAR terminal := IIF(Console.IsInputRedirected,BasicTextTerminal{Console.In,Console.Out,options:VideoProfile},BasicTextTerminal{Console.In,Console.Out,BasicConsoleKeySource{},options:VideoProfile})
        IF options:ProgramPath != NULL
            USING VAR session := BasicSession{terminal,printers,options:DoubleMath,options:SessionOptions}
            USING VAR cancellation := CancellationTokenSource{}
            LOCAL cancelHandler AS ConsoleCancelEventHandler
            cancelHandler := { sender,eventArgs =>
                eventArgs:Cancel := TRUE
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
            runner:RequestBreak()
        }
        IF !Console.IsInputRedirected
            Console.CancelKeyPress += breakHandler
        ENDIF
        TRY
            runner:Run(NULL,CancellationToken.None)
        FINALLY
            IF !Console.IsInputRedirected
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
