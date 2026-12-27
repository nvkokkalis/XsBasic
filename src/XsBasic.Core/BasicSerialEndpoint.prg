USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC INTERFACE IBasicSerialEndpoint INHERIT IBasicCharacterDevice
    PROPERTY AvailableBytes AS INT GET
    PROPERTY ModemStatus AS BYTE GET
END INTERFACE

// A virtual connection returns its transmitted bytes through a bounded
// receive queue. Inject also permits deterministic external input in tests.
PUBLIC SEALED CLASS BasicLoopbackSerialEndpoint IMPLEMENTS IBasicSerialEndpoint
    PRIVATE INITONLY _capacity AS INT
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE INITONLY _received := Queue<BYTE>{} AS Queue<BYTE>
    PRIVATE _closed AS LOGIC

    PUBLIC CONSTRUCTOR(capacity AS INT)
        IF capacity < 1
            THROW ArgumentOutOfRangeException{"capacity"}
        ENDIF
        _capacity := capacity
    END CONSTRUCTOR

    PUBLIC PROPERTY AvailableBytes AS INT
        GET
            Monitor.Enter(_gate)
            TRY
                RETURN _received:Count
            FINALLY
                Monitor.Exit(_gate)
            END TRY
        END GET
    END PROPERTY

    PUBLIC PROPERTY ModemStatus AS BYTE => 0xB0

    PUBLIC METHOD Inject(bytes AS BYTE[]) AS VOID
        Monitor.Enter(_gate)
        TRY
            ObjectDisposedException.ThrowIf(_closed,SELF)
            IF bytes:Length > _capacity-_received:Count
                THROW BasicRuntimeException{69}
            ENDIF
            FOREACH character AS BYTE IN bytes
                _received:Enqueue(character)
            NEXT
            Monitor.PulseAll(_gate)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        Monitor.Enter(_gate)
        TRY
            DO WHILE TRUE
                cancellation.ThrowIfCancellationRequested()
                ObjectDisposedException.ThrowIf(_closed,SELF)
                IF _received:Count > 0
                    RETURN _received:Dequeue()
                ENDIF
                Monitor.Wait(_gate,10)
            ENDDO
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        Inject(<BYTE>{character})
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Monitor.Enter(_gate)
        TRY
            _closed := TRUE
            _received:Clear()
            Monitor.PulseAll(_gate)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
