USING System
USING System.Collections.Concurrent
USING System.Collections.Generic
USING System.Diagnostics
USING System.Globalization
USING System.IO
USING System.Text
USING System.Threading
USING System.Threading.Tasks
NAMESPACE XsBasic.Core

// The core's shell command delegates execution to an explicitly configured
// service. The same terminal is used by the desktop and console hosts.
PUBLIC INTERFACE IBasicShellService
    METHOD Run(command AS STRING?, workingDirectory AS STRING, environmentEntries AS IReadOnlyDictionary<STRING,STRING>, terminal AS BasicTextTerminal, cancellation AS CancellationToken) AS INT
END INTERFACE

INTERNAL SEALED CLASS BasicShellOutput
    INTERNAL PROPERTY Text AS STRING AUTO GET
    INTERNAL PROPERTY ErrorStream AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(text AS STRING, errorStream AS LOGIC)
        SELF:Text := text
        SELF:ErrorStream := errorStream
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicWindowsShell IMPLEMENTS IBasicShellService
    PRIVATE INITONLY _executable AS STRING

    INTERNAL CONSTRUCTOR(executable AS STRING)
        _executable := executable
    END CONSTRUCTOR

    PUBLIC METHOD Run(command AS STRING?, workingDirectory AS STRING, environmentEntries AS IReadOnlyDictionary<STRING,STRING>, terminal AS BasicTextTerminal, cancellation AS CancellationToken) AS INT
        cancellation.ThrowIfCancellationRequested()
        Encoding.RegisterProvider(CodePagesEncodingProvider.Instance)
        VAR oemEncoding := Encoding.GetEncoding(CultureInfo.CurrentCulture.TextInfo.OEMCodePage)
        VAR start := ProcessStartInfo{_executable}
        // cmd /S strips the enclosing quotes and interprets the original
        // command string, including any quoted paths and DOS redirection.
        start:Arguments := IIF(command == NULL,"/D /Q",e"/D /S /C \""+command+e"\"")
        start:WorkingDirectory := workingDirectory
        start:UseShellExecute := FALSE
        start:CreateNoWindow := TRUE
        start:RedirectStandardInput := TRUE
        start:RedirectStandardOutput := TRUE
        start:RedirectStandardError := TRUE
        start:StandardInputEncoding := oemEncoding
        start:StandardOutputEncoding := oemEncoding
        start:StandardErrorEncoding := oemEncoding
        start:Environment:Clear()
        FOREACH entry AS KeyValuePair<STRING,STRING> IN environmentEntries
            start:Environment[entry:Key] := entry:Value
        NEXT

        USING VAR child := Process{}
        child:StartInfo := start
        USING VAR pumpCancellation := CancellationTokenSource.CreateLinkedTokenSource(cancellation)
        USING VAR output := BlockingCollection<BasicShellOutput>{128}
        IF !child:Start()
            THROW BasicRuntimeException{53}
        ENDIF
        LOCAL standardOutput := NULL AS Task?
        LOCAL standardError := NULL AS Task?
        TRY
            standardOutput := Task.Run({ => Pump(child:StandardOutput,output,FALSE,pumpCancellation:Token) })
            standardError := Task.Run({ => Pump(child:StandardError,output,TRUE,pumpCancellation:Token) })
            // A redirected BASIC command stream remains available to BASIC
            // during a one-shot command. Interactive SHELL takes its input
            // from the stream until EXIT or EOF. Commands can use <file.
            VAR inputOpen := command == NULL .OR. !terminal:ShellInputRedirected
            IF !inputOpen
                CloseInput(child)
            ENDIF
            VAR line := StringBuilder{}
            VAR errorTail := StringBuilder{}
            VAR missingCommand := FALSE
            LOCAL idleSinceExit := -1 AS INT64
            DO WHILE TRUE
                cancellation.ThrowIfCancellationRequested()
                terminal:WaitUntilReady(cancellation)
                VAR wroteOutput := FALSE
                DO WHILE output:TryTake(OUT VAR chunk)
                    cancellation.ThrowIfCancellationRequested()
                    terminal:WriteText(terminal:CodePage:Decode(terminal:CodePage:EncodeHostText(chunk:Text)))
                    IF chunk:ErrorStream .AND. !missingCommand
                        errorTail:Append(chunk:Text)
                        missingCommand := errorTail:ToString():Contains("is not recognized as an internal or external command",StringComparison.OrdinalIgnoreCase)
                        IF errorTail:Length > 512
                            errorTail:Remove(0,errorTail:Length-512)
                        ENDIF
                    ENDIF
                    wroteOutput := TRUE
                ENDDO
                IF standardOutput:IsFaulted
                    standardOutput:GetAwaiter():GetResult()
                ENDIF
                IF standardError:IsFaulted
                    standardError:GetAwaiter():GetResult()
                ENDIF
                IF child:HasExited
                    IF standardOutput:IsCompleted .AND. standardError:IsCompleted .AND. output:Count == 0
                        EXIT
                    ENDIF
                    IF wroteOutput .OR. idleSinceExit < 0
                        idleSinceExit := Environment.TickCount64
                    ELSEIF Environment.TickCount64-idleSinceExit >= 500
                        // A detached descendant may hold a redirected pipe
                        // open after the command interpreter has returned.
                        EXIT
                    ENDIF
                ELSEIF inputOpen
                    inputOpen := ForwardInput(child,terminal,line,command == NULL,cancellation)
                ENDIF
                cancellation.WaitHandle:WaitOne(10)
            ENDDO
            // Some cmd.exe versions exit with 1 rather than 9009 for an
            // unrecognized command. Normalize that specific diagnostic.
            IF command != NULL .AND. child:ExitCode == 1 .AND. missingCommand
                RETURN 9009
            ENDIF
            RETURN child:ExitCode
        FINALLY
            pumpCancellation:Cancel()
            IF !child:HasExited
                TRY
                    child:Kill(TRUE)
                CATCH AS InvalidOperationException WHEN child:HasExited
                    NOP
                END TRY
                child:WaitForExit()
            ENDIF
            CloseInput(child)
            child:StandardOutput:Dispose()
            child:StandardError:Dispose()
            IF standardOutput != NULL
                standardOutput:GetAwaiter():GetResult()
            ENDIF
            IF standardError != NULL
                standardError:GetAwaiter():GetResult()
            ENDIF
        END TRY
    END METHOD

    PRIVATE STATIC METHOD Pump(reader AS StreamReader, output AS BlockingCollection<BasicShellOutput>, errorStream AS LOGIC, cancellation AS CancellationToken) AS VOID
        VAR buffer := CHAR[]{512}
        TRY
            DO WHILE !cancellation:IsCancellationRequested
                VAR count := reader:ReadAsync(buffer:AsMemory(),cancellation):AsTask():GetAwaiter():GetResult()
                IF count == 0
                    RETURN
                ENDIF
                output:Add(BasicShellOutput{String{buffer,0,count},errorStream},cancellation)
            ENDDO
        CATCH AS OperationCanceledException WHEN cancellation:IsCancellationRequested
            NOP
        CATCH AS IOException WHEN cancellation:IsCancellationRequested
            NOP
        CATCH AS ObjectDisposedException WHEN cancellation:IsCancellationRequested
            NOP
        END TRY
    END METHOD

    PRIVATE STATIC METHOD ForwardInput(child AS Process, terminal AS BasicTextTerminal, line AS StringBuilder, interactive AS LOGIC, cancellation AS CancellationToken) AS LOGIC
        VAR keyText := terminal:ReadShellKey(cancellation)
        IF keyText:Length == 0
            IF terminal:ShellInputEnded
                CloseInput(child)
                RETURN FALSE
            ENDIF
            RETURN TRUE
        ENDIF
        IF keyText:Length != 1
            RETURN TRUE
        ENDIF
        VAR character := keyText[0]
        SWITCH (INT)character
        CASE 8
            IF line:Length > 0
                line:Length--
                IF !terminal:ShellInputRedirected
                    terminal:WriteText(keyText)
                ENDIF
            ENDIF
        CASE 13
        CASE 10
            IF character == (CHAR)13
                terminal:SkipShellLineFeed()
            ENDIF
            IF !terminal:ShellInputRedirected
                terminal:NewLine()
            ENDIF
            VAR text := line:ToString()
            line:Clear()
            TRY
                child:StandardInput:WriteLine(text)
                child:StandardInput:Flush()
            CATCH AS IOException
                // The command can finish or close its input while a key is
                // being forwarded. Its output and exit status still matter.
                RETURN FALSE
            END TRY
            IF interactive .AND. String.Equals(text:Trim(),"EXIT",StringComparison.OrdinalIgnoreCase)
                CloseInput(child)
                RETURN FALSE
            ENDIF
        CASE 26
            CloseInput(child)
            RETURN FALSE
        OTHERWISE
            IF character >= ' '
                line:Append(character)
                IF !terminal:ShellInputRedirected
                    terminal:WriteText(keyText)
                ENDIF
            ENDIF
        END SWITCH
        RETURN TRUE
    END METHOD

    PRIVATE STATIC METHOD CloseInput(child AS Process) AS VOID
        TRY
            child:StandardInput:Close()
        CATCH AS IOException
            NOP
        END TRY
    END METHOD
END CLASS
