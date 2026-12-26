USING System
USING System.Threading
USING XsBasic.Core
USING XsBasic.Cli

FUNCTION Start(args AS STRING[]) AS INT
    VAR terminal := IIF(Console.IsInputRedirected,BasicTextTerminal{Console.In,Console.Out},BasicTextTerminal{Console.In,Console.Out,BasicConsoleKeySource{}})
    IF args:Length > 0
        VAR session := BasicSession{terminal}
        RETURN IIF(session:RunFile(args[0],CancellationToken.None),0,1)
    ENDIF
    VAR runner := BasicInteractiveRunner{terminal}
    runner:Run(NULL,CancellationToken.None)
    RETURN 0
END FUNCTION
