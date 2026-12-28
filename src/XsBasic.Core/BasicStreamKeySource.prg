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
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE INITONLY _immediate AS LOGIC
    PRIVATE _pending AS Task<INT>?
    PRIVATE _lookahead := -1 AS INT
    PRIVATE _skipLineFeed AS LOGIC
    PRIVATE _eof AS LOGIC
    INTERNAL PROPERTY IsEof AS LOGIC => _eof
    INTERNAL PROPERTY PhysicalEnd AS LOGIC AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(reader AS TextReader, codePage := NULL AS BasicCodePage?)
        _reader := reader
        _codePage := codePage ?? BasicCodePage.Default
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
                RETURN IIF(entered:Count == 0,NULL,_codePage:Decode(entered:ToArray()))
            ENDIF
            SWITCH (INT)key:CharacterCode
            CASE 3
                THROW OperationCanceledException{cancellation}
            CASE 13
                _skipLineFeed := TRUE
                RETURN _codePage:Decode(entered:ToArray())
            CASE 10
                RETURN _codePage:Decode(entered:ToArray())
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

    INTERNAL METHOD AtEnd(cancellation AS CancellationToken) AS LOGIC
        // EOF(0) probes the shared redirected stream. Preserve any byte
        // observed by the probe for INPUT, INKEY$ or the command reader.
        cancellation.ThrowIfCancellationRequested()
        IF _lookahead < 0
            _lookahead := ReadCharacter(TRUE,cancellation)
        ENDIF
        RETURN _lookahead < 0
    END METHOD

    PRIVATE METHOD ReadCharacter(waitForInput AS LOGIC, cancellation AS CancellationToken) AS INT
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            IF _lookahead >= 0
                VAR buffered := _lookahead
                _lookahead := -1
                RETURN buffered
            ENDIF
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
            // DOS redirected input ends at Ctrl+Z as well as a physical
            // end of stream. Physical keyboard key sources retain Ctrl+Z.
            IF code < 0 .OR. code == 26
                _eof := TRUE
                PhysicalEnd := code < 0
                RETURN -1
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

    PRIVATE METHOD ToKey(code AS INT) AS BasicKeyStroke?
        IF code < 0
            RETURN NULL
        ENDIF
        VAR bytes := _codePage:Encode(((CHAR)code):ToString())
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

// Exhausting redirected DOS standard input returns to the host. This
// condition cannot enter a BASIC ON ERROR handler.
INTERNAL SEALED CLASS BasicHostInputEndedException INHERIT Exception
END CLASS
