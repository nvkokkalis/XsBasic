USING System
USING System.Collections.Concurrent
USING System.Threading
USING System.Threading.Tasks
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicSourceEditAction
    INTERNAL PROPERTY Draft AS BasicSourceDraft? AUTO GET
    INTERNAL PROPERTY Completion AS TaskCompletionSource<LOGIC>? AUTO GET
    INTERNAL PROPERTY RunProgram AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(draft AS BasicSourceDraft)
        SELF:Draft := draft
        Completion := TaskCompletionSource<LOGIC>{TaskCreationOptions.RunContinuationsAsynchronously}
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(runProgram AS LOGIC)
        SELF:RunProgram := runProgram
    END CONSTRUCTOR
END CLASS

// The UI owns the draft text. The interpreter thread services these actions
// while ordinary command input is suspended. Each response is asynchronous
// so that neither thread must execute the other's continuations inline.
PUBLIC SEALED CLASS BasicSourceEditSession
    PRIVATE INITONLY _snapshot := TaskCompletionSource<BasicSourceDocument>{TaskCreationOptions.RunContinuationsAsynchronously} AS TaskCompletionSource<BasicSourceDocument>
    PRIVATE INITONLY _actions := BlockingCollection<BasicSourceEditAction>{} AS BlockingCollection<BasicSourceEditAction>
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE _closed AS LOGIC
    PRIVATE _completed AS LOGIC
    PUBLIC PROPERTY Snapshot AS Task<BasicSourceDocument> => _snapshot:Task

    INTERNAL CONSTRUCTOR()
        NOP
    END CONSTRUCTOR

    PUBLIC METHOD ApplyAsync(draft AS BasicSourceDraft) AS Task<LOGIC>
        ArgumentNullException.ThrowIfNull(draft)
        VAR action := BasicSourceEditAction{draft}
        Monitor.Enter(_gate)
        TRY
            IF _closed
                action:Completion:TrySetException(InvalidOperationException{"The source editor is closed."})
            ELSE
                _actions:Add(action)
            ENDIF
        FINALLY
            Monitor.Exit(_gate)
        END TRY
        RETURN action:Completion:Task
    END METHOD

    PUBLIC METHOD Close(runProgram := FALSE AS LOGIC) AS VOID
        Monitor.Enter(_gate)
        TRY
            IF !_closed
                _closed := TRUE
                _actions:Add(BasicSourceEditAction{runProgram})
                _actions:CompleteAdding()
            ENDIF
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD Publish(document AS BasicSourceDocument) AS VOID
        _snapshot:TrySetResult(document)
    END METHOD

    INTERNAL METHOD Take(cancellation AS CancellationToken) AS BasicSourceEditAction
        RETURN _actions:Take(cancellation)
    END METHOD

    INTERNAL METHOD Complete(failure := NULL AS Exception?) AS VOID
        VAR stopped := failure ?? InvalidOperationException{"The source editor is closed."}
        _snapshot:TrySetException(stopped)
        Monitor.Enter(_gate)
        TRY
            IF _completed
                RETURN
            ENDIF
            _closed := TRUE
            _completed := TRUE
            _actions:CompleteAdding()
            DO WHILE _actions:TryTake(OUT VAR action)
                action:Completion?:TrySetException(stopped)
            ENDDO
            _actions:Dispose()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
