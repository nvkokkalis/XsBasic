USING System
USING System.IO
USING System.Threading
USING XsBasic.Core
USING XsBasic.Cli

FUNCTION Start(args AS STRING[]) AS INT
    TRY
        VAR options := BasicHostOptions{args,!Console.IsInputRedirected .AND. !Console.IsOutputRedirected}
        IF options:ShowVersion
            Console.Out:WriteLine(BasicProductInfo.DisplayName)
            RETURN 0
        ENDIF
        IF options:ListCodePages
            Console.Out:Write(BasicCodePage.CatalogText())
            RETURN 0
        ENDIF
        VAR page := options:SessionOptions:CodePage
        USING VAR printerStream := options:OpenPrinterStream()
        VAR printers := BasicPrinters{printerStream,page}
        USING VAR screenOutput := BasicAttachedConsole.OpenScreen()
        USING VAR consoleKeys := IIF(Console.IsInputRedirected,BasicConsoleKeySource.OpenAttached(page),BasicConsoleKeySource{NULL,screenOutput,page})
        USING VAR redirectedInput := IIF(Console.IsInputRedirected,StreamReader{Console.OpenStandardInput(),page:DosEncoding,FALSE,1024,TRUE},NULL)
        USING VAR redirectedOutput := IIF(Console.IsOutputRedirected,StreamWriter{Console.OpenStandardOutput(),page:DosEncoding,1024,TRUE},NULL)
        LOCAL input AS TextReader
        LOCAL output AS TextWriter
        input := (TextReader)redirectedInput ?? Console.In
        output := (TextWriter)redirectedOutput ?? (TextWriter)screenOutput ?? Console.Out
        IF redirectedOutput != NULL
            redirectedOutput:AutoFlush := TRUE
        ENDIF
        VAR terminal := BasicTextTerminal{input,output,options:VideoProfile,consoleKeys,Console.IsInputRedirected,IIF(Console.IsOutputRedirected,screenOutput,NULL),Console.IsOutputRedirected,TRUE,page}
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
        Console.CancelKeyPress += breakHandler
        TRY
            runner:Run(NULL,CancellationToken.None)
        FINALLY
            Console.CancelKeyPress -= breakHandler
        END TRY
        RETURN runner:ExitCode
    CATCH ex AS ArgumentException
        Console.Error:WriteLine(ex:Message)
    CATCH ex AS IOException
        Console.Error:WriteLine(ex:Message)
    CATCH ex AS UnauthorizedAccessException
        Console.Error:WriteLine(ex:Message)
    END TRY
    RETURN 1
END FUNCTION
