USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING System.Threading.Tasks
NAMESPACE XsBasic.Core

// A stream has one read cursor, shared by line input and raw keyboard reads.
// A pending read keeps INKEY$ nonblocking even when a pipe has no data yet.
INTERNAL SEALED CLASS BasicStreamKeySource IMPLEMENTS IBasicKeySource
    PRIVATE INITONLY _reader AS TextReader
    PRIVATE INITONLY _immediate AS LOGIC
    PRIVATE _pending AS Task<INT>?
    PRIVATE _skipLineFeed AS LOGIC
    PRIVATE _eof AS LOGIC
    INTERNAL PROPERTY IsEof AS LOGIC => _eof

    PUBLIC CONSTRUCTOR(reader AS TextReader)
        _reader := reader
        _immediate := reader IS StringReader .OR. Object.ReferenceEquals(reader,TextReader.Null)
    END CONSTRUCTOR

    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        RETURN ToKey(ReadCharacter(FALSE,CancellationToken.None))
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        RETURN ToKey(ReadCharacter(TRUE,cancellation))
    END METHOD

    PUBLIC METHOD ReadLine(cancellation AS CancellationToken) AS STRING?
        VAR entered := List<BYTE>{}
        DO WHILE TRUE
            VAR key := Read(cancellation)
            IF key == NULL
                RETURN IIF(entered:Count == 0,NULL,BasicText.Decode(entered:ToArray()))
            ENDIF
            SWITCH (INT)key:CharacterCode
            CASE 3
                THROW OperationCanceledException{cancellation}
            CASE 13
                _skipLineFeed := TRUE
                RETURN BasicText.Decode(entered:ToArray())
            CASE 10
                RETURN BasicText.Decode(entered:ToArray())
            OTHERWISE
                IF entered:Count < 255
                    entered:Add(key:CharacterCode)
                ENDIF
            END SWITCH
        ENDDO
    END METHOD

    INTERNAL METHOD SkipLineFeed() AS VOID
        _skipLineFeed := TRUE
    END METHOD

    PRIVATE METHOD ReadCharacter(waitForInput AS LOGIC, cancellation AS CancellationToken) AS INT
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            IF _eof
                RETURN -1
            ENDIF
            LOCAL code AS INT
            IF _immediate
                code := _reader:Read()
            ELSE
                IF _pending == NULL
                    _pending := Task.Run<INT>({ => _reader:Read() })
                ENDIF
                IF !waitForInput .AND. !_pending:IsCompleted
                    RETURN -2
                ENDIF
                // Cancellation leaves the single pending read available to the next operation.
                code := _pending:WaitAsync(cancellation):GetAwaiter():GetResult()
                _pending := NULL
            ENDIF
            IF code < 0
                _eof := TRUE
            ENDIF
            IF _skipLineFeed
                _skipLineFeed := FALSE
                IF code == 10
                    LOOP
                ENDIF
            ENDIF
            RETURN code
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD ToKey(code AS INT) AS BasicKeyStroke?
        IF code < 0
            RETURN NULL
        ENDIF
        VAR bytes := BasicText.Encode(((CHAR)code):ToString())
        RETURN BasicKeyStroke{bytes[0]}
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        // Stream input is a script or caller-owned reader. Leave its unread data intact.
        NOP
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
    END METHOD
END CLASS
