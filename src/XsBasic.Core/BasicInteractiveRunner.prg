USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// The host owns the lifetime; a separate operation token permits Ctrl+Break
// to interrupt a command or INPUT without ending the interpreter session.
PUBLIC SEALED CLASS BasicInteractiveRunner IMPLEMENTS IDisposable
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _session AS BasicSession
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE _operation AS CancellationTokenSource?
    PRIVATE _readingCommand AS LOGIC
    PRIVATE _sourceRequest AS BasicSourceEditSession?
    PUBLIC PROPERTY PeripheralInput AS BasicPeripheralInput => _session:PeripheralInput
    PUBLIC PROPERTY ExitCode AS INT => _session:HostExitCode
    PUBLIC METHOD CanTrapBreak(modifiers AS BYTE) AS LOGIC
        RETURN _session:CanTrapBreak(modifiers)
    END METHOD

    PUBLIC PROPERTY CanEditSource AS LOGIC
        GET
            Monitor.Enter(_gate)
            TRY
                RETURN _readingCommand .AND. _sourceRequest == NULL .AND. _operation != NULL .AND. !_operation:IsCancellationRequested
            FINALLY
                Monitor.Exit(_gate)
            END TRY
        END GET
    END PROPERTY

    PUBLIC METHOD TryOpenSourceEditor() AS BasicSourceEditSession?
        Monitor.Enter(_gate)
        TRY
            IF !_readingCommand .OR. _sourceRequest != NULL .OR. _operation == NULL .OR. _operation:IsCancellationRequested
                RETURN NULL
            ENDIF
            VAR request := BasicSourceEditSession{}
            _sourceRequest := request
            _readingCommand := FALSE
            // Cancel only the ordinary prompt read. The worker distinguishes
            // this host request from a BASIC break or the lifetime token.
            _operation:Cancel()
            RETURN request
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal)
        SELF(terminal,BasicPrinters{NULL,terminal:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters)
        SELF(terminal,printers,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters, doubleMath AS LOGIC)
        SELF(terminal,printers,doubleMath,BasicSessionOptions{codePage := terminal:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters, doubleMath AS LOGIC, options AS BasicSessionOptions)
        _terminal := terminal
        _session := BasicSession{terminal,printers,doubleMath,options}
    END CONSTRUCTOR

    PUBLIC METHOD RequestBreak() AS VOID
        Monitor.Enter(_gate)
        TRY
            _operation?:Cancel()
            _terminal:DiscardPendingKeys()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        _session:Dispose()
    END METHOD

    // Called on the interpreter thread. The terminal and session are never
    // accessed for rendering or command execution on the host's UI thread.
    PUBLIC METHOD Run(filename AS STRING?, cancellation AS CancellationToken) AS VOID
        TRY
            RunCore(filename,cancellation)
        FINALLY
            TakeSourceRequest()?:Complete(OperationCanceledException{"The interpreter session ended."})
            _session:Dispose()
        END TRY
    END METHOD

    PRIVATE METHOD RunCore(filename AS STRING?, cancellation AS CancellationToken) AS VOID
        IF cancellation:IsCancellationRequested
            RETURN
        ENDIF
        _terminal:WriteText(BasicProductInfo.StartupBanner)
        _terminal:NewLine()
        IF filename != NULL
            VAR operation := BeginOperation(cancellation)
            TRY
                _session:RunFile(filename,operation:Token)
            FINALLY
                EndOperation(operation)
            END TRY
        ENDIF
        IF !cancellation:IsCancellationRequested .AND. !_session:ExitRequested
            FinishCommand(FALSE,TRUE)
        ENDIF

        DO WHILE !cancellation:IsCancellationRequested .AND. !_session:ExitRequested
            VAR operation := BeginOperation(cancellation)
            TRY
                VAR autoPrompt := _session:AutoPrompt
                LOCAL line AS STRING?
                SetReadingCommand(autoPrompt == NULL)
                TRY
                    line := IIF(autoPrompt == NULL,_terminal:ReadCommandLine(operation:Token),_terminal:ReadAutomaticLine(autoPrompt,operation:Token))
                FINALLY
                    SetReadingCommand(FALSE)
                END TRY
                IF HasSourceRequest()
                    // Enter can race a host request. When the request wins
                    // the gate, the prompt command is not submitted.
                    operation:Token:ThrowIfCancellationRequested()
                ENDIF
                IF line == NULL
                    _session:CancelAuto()
                    RETURN
                ENDIF
                _terminal:EndCommandInput(autoPrompt != NULL)
                operation:Token:ThrowIfCancellationRequested()
                IF autoPrompt == NULL .AND. String.IsNullOrWhiteSpace(line)
                    LOOP
                ENDIF
                VAR numbered := autoPrompt != NULL .OR. BasicProgram.IsNumberedLine(line)
                VAR succeeded := _session:SubmitLine(line,operation:Token)
                IF !cancellation:IsCancellationRequested .AND. !_session:ExitRequested
                    FinishCommand(numbered,succeeded)
                ENDIF
            CATCH AS OperationCanceledException
                IF !HasSourceRequest()
                    _session:CancelAuto()
                    IF !cancellation:IsCancellationRequested
                        IF _terminal:HasRedirectedOutput
                            _session:InterruptExecution()
                        ELSE
                            ShowPrompt()
                        ENDIF
                    ENDIF
                ENDIF
            CATCH AS IOException
                _session:CancelAuto()
                IF _terminal:StandardOutput:Column != 0
                    _terminal:NewLine()
                ENDIF
                _terminal:WriteText(BasicErrors.MessageFor(57))
                _terminal:NewLine()
                ShowPrompt()
            FINALLY
                EndOperation(operation)
            END TRY
            VAR sourceEditor := TakeSourceRequest()
            IF sourceEditor != NULL
                ServeSourceEditor(sourceEditor,cancellation)
            ENDIF
        ENDDO
    END METHOD

    PRIVATE METHOD SetReadingCommand(reading AS LOGIC) AS VOID
        Monitor.Enter(_gate)
        TRY
            _readingCommand := reading
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD HasSourceRequest() AS LOGIC
        Monitor.Enter(_gate)
        TRY
            RETURN _sourceRequest != NULL
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD TakeSourceRequest() AS BasicSourceEditSession?
        Monitor.Enter(_gate)
        TRY
            VAR request := _sourceRequest
            _sourceRequest := NULL
            RETURN request
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD ServeSourceEditor(editor AS BasicSourceEditSession, cancellation AS CancellationToken) AS VOID
        LOCAL changed := FALSE AS LOGIC
        LOCAL runProgram := FALSE AS LOGIC
        LOCAL failure := NULL AS Exception?
        TRY
            cancellation.ThrowIfCancellationRequested()
            editor:Publish(_session:CaptureSourceDocument())
            DO WHILE TRUE
                VAR action := editor:Take(cancellation)
                IF action:Draft == NULL
                    runProgram := action:RunProgram
                    EXIT
                ENDIF
                TRY
                    cancellation.ThrowIfCancellationRequested()
                    VAR installed := _session:ApplySourceDraft(action:Draft)
                    changed := changed .OR. installed
                    action:Completion:TrySetResult(installed)
                CATCH ex AS Exception
                    action:Completion:TrySetException(ex)
                    IF !(ex IS BasicRuntimeException .OR. ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS ArgumentException)
                        THROW
                    ENDIF
                END TRY
            ENDDO
        CATCH ex AS Exception
            failure := ex
            IF !(ex IS BasicRuntimeException .OR. ex IS OperationCanceledException .OR. ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS ArgumentException)
                THROW
            ENDIF
        FINALLY
            editor:Complete(failure)
        END TRY
        IF cancellation:IsCancellationRequested .OR. failure != NULL
            RETURN
        ENDIF
        IF changed .OR. runProgram
            _terminal:DiscardPendingKeys()
        ENDIF
        IF runProgram
            VAR operation := BeginOperation(cancellation)
            TRY
                VAR succeeded := _session:SubmitLine("RUN",operation:Token)
                IF !cancellation:IsCancellationRequested .AND. !_session:ExitRequested
                    FinishCommand(FALSE,succeeded)
                ENDIF
            FINALLY
                EndOperation(operation)
            END TRY
        ELSEIF changed
            ShowPrompt()
        ENDIF
    END METHOD

    PRIVATE METHOD FinishCommand(numbered AS LOGIC, succeeded AS LOGIC) AS VOID
        IF _session:AutoPrompt != NULL
            RETURN
        ENDIF
        VAR request := _session:TakeEditRequest()
        IF request != NULL
            IF request:AfterError
                ShowPrompt()
            ENDIF
            _terminal:ShowEditLine(request:Text,request:CursorOffset)
        ELSEIF !numbered .OR. !succeeded
            ShowPrompt()
        ENDIF
    END METHOD

    PRIVATE METHOD ShowPrompt() AS VOID
        // GWMAIN READY calls CRDONZ before the Ok message.
        _terminal:PrepareCommandPrompt()
        IF _terminal:StandardOutput:Column != 0
            _terminal:NewLine()
        ENDIF
        _terminal:WriteText("Ok")
        _terminal:NewLine()
        _terminal:PublishSnapshot(TRUE)
    END METHOD

    PRIVATE METHOD BeginOperation(cancellation AS CancellationToken) AS CancellationTokenSource
        VAR operation := CancellationTokenSource.CreateLinkedTokenSource(cancellation)
        Monitor.Enter(_gate)
        TRY
            _operation := operation
        FINALLY
            Monitor.Exit(_gate)
        END TRY
        RETURN operation
    END METHOD

    PRIVATE METHOD EndOperation(operation AS CancellationTokenSource) AS VOID
        Monitor.Enter(_gate)
        TRY
            _readingCommand := FALSE
            _operation := NULL
            operation:Dispose()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
