USING System
USING System.Threading
USING XsBasic.Core

FUNCTION Start(args AS STRING[]) AS INT
    VAR session := BasicSession{Console.In,Console.Out}
    IF args:Length > 0
        RETURN IIF(session:RunFile(args[0],CancellationToken.None),0,1)
    ENDIF
    Console.WriteLine("XsBasic")
    Console.WriteLine("Ok")
    DO WHILE !session:ExitRequested
        VAR line := Console.ReadLine()
        IF line == NULL
            EXIT
        ENDIF
        session:SubmitLine(line,CancellationToken.None)
        IF !session:ExitRequested .AND. !System.Text.RegularExpressions.Regex.IsMatch(line,"^\s*[0-9]")
            Console.WriteLine("Ok")
        ENDIF
    ENDDO
    RETURN 0
END FUNCTION
