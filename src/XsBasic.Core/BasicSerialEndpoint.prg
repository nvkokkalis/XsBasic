USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC INTERFACE IBasicSerialEndpoint INHERIT IBasicCharacterDevice
    PROPERTY AvailableBytes AS INT GET
    PROPERTY ModemStatus AS BYTE GET
END INTERFACE

// Built-in receive adapters expose raw UART reads and a BASIC read-time
// fault check. External character-device endpoints keep their byte contract.
INTERNAL INTERFACE IBasicSerialReceiveControl
    METHOD ReadPortByte(cancellation AS CancellationToken) AS INT
    METHOD CheckReceiveFaults() AS VOID
END INTERFACE

INTERNAL SEALED CLASS BasicSerialReceiveFaults
    PRIVATE _full AS LOGIC
    PRIVATE _overflow AS LOGIC
    PRIVATE _lineFault AS LOGIC

    INTERNAL METHOD Observe(queuedBytes AS INT64, capacity AS INT, overflow := FALSE AS LOGIC, lineFault := FALSE AS LOGIC) AS VOID
        VAR nowFull := queuedBytes >= capacity
        _overflow := _overflow .OR. overflow .OR. (nowFull .AND. !_full)
        _lineFault := _lineFault .OR. lineFault
        _full := nowFull
    END METHOD

    INTERNAL METHOD CheckInput() AS VOID
        // A retry can consume the retained data after one report. A newly
        // filled queue or another receive fault arms the corresponding latch.
        IF _overflow
            _overflow := FALSE
            THROW BasicRuntimeException{69}
        ENDIF
        IF _lineFault
            _lineFault := FALSE
            THROW BasicRuntimeException{57}
        ENDIF
    END METHOD
END CLASS

// A virtual connection returns its transmitted bytes through a bounded
// receive queue. Inject also permits deterministic external input in tests.
PUBLIC SEALED CLASS BasicLoopbackSerialEndpoint IMPLEMENTS IBasicSerialEndpoint, IBasicSerialReceiveControl
    PRIVATE INITONLY _capacity AS INT
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE INITONLY _received := Queue<BYTE>{} AS Queue<BYTE>
    PRIVATE INITONLY _faults := BasicSerialReceiveFaults{} AS BasicSerialReceiveFaults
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
        Receive(bytes,FALSE)
    END METHOD

    PRIVATE METHOD Receive(bytes AS BYTE[], synchronous AS LOGIC) AS VOID
        Monitor.Enter(_gate)
        TRY
            ObjectDisposedException.ThrowIf(_closed,SELF)
            VAR count := Math.Min(bytes:Length,_capacity-_received:Count)
            IF synchronous .AND. count < bytes:Length
                _faults:Observe(_received:Count,_capacity,TRUE)
                THROW BasicRuntimeException{69}
            ENDIF
            // External arrival keeps the available prefix. Excess bytes
            // become a receive fault observed by the next BASIC input.
            FOR VAR index := 0 UPTO count-1
                _received:Enqueue(bytes[index])
            NEXT
            _faults:Observe(_received:Count,_capacity,count < bytes:Length)
            Monitor.PulseAll(_gate)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        RETURN ReadReceivedByte(cancellation,TRUE)
    END METHOD

    PUBLIC METHOD ReadPortByte(cancellation AS CancellationToken) AS INT
        RETURN ReadReceivedByte(cancellation,FALSE)
    END METHOD

    PUBLIC METHOD CheckReceiveFaults() AS VOID
        Monitor.Enter(_gate)
        TRY
            ObjectDisposedException.ThrowIf(_closed,SELF)
            _faults:CheckInput()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD ReadReceivedByte(cancellation AS CancellationToken, reportFaults AS LOGIC) AS INT
        Monitor.Enter(_gate)
        TRY
            DO WHILE TRUE
                cancellation.ThrowIfCancellationRequested()
                ObjectDisposedException.ThrowIf(_closed,SELF)
                IF reportFaults
                    _faults:CheckInput()
                ENDIF
                IF _received:Count > 0
                    VAR character := _received:Dequeue()
                    _faults:Observe(_received:Count,_capacity)
                    RETURN character
                ENDIF
                Monitor.Wait(_gate,10)
            ENDDO
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        Receive(<BYTE>{character},TRUE)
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
