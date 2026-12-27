USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicSpeakerTone
    PUBLIC PROPERTY Frequency AS INT AUTO GET
    PUBLIC PROPERTY Duration AS TimeSpan AUTO GET
    PUBLIC PROPERTY Indefinite AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(frequency AS INT, duration AS TimeSpan, indefinite := FALSE AS LOGIC)
        SELF:Frequency := frequency
        SELF:Duration := duration
        SELF:Indefinite := indefinite
    END CONSTRUCTOR
END CLASS

PUBLIC INTERFACE IBasicAudioSink INHERIT IDisposable
    METHOD Submit(tone AS BasicSpeakerTone) AS VOID
    METHOD Reset() AS VOID
END INTERFACE

// The sound clock is authoritative even in silent/headless execution. The
// output adapter receives immutable tones and never changes BASIC state.
INTERNAL SEALED CLASS BasicSoundEngine IMPLEMENTS IDisposable
    PRIVATE CONST Capacity := 32 AS INT
    PRIVATE INITONLY _source AS TimeProvider
    PRIVATE INITONLY _started AS INT64
    PRIVATE INITONLY _sink AS IBasicAudioSink?
    PRIVATE INITONLY _pending := Queue<BasicSpeakerTone>{} AS Queue<BasicSpeakerTone>
    PRIVATE _active AS BasicSpeakerTone?
    PRIVATE _activeEnd AS INT64
    PRIVATE _portTone AS LOGIC
    PRIVATE _disposed AS LOGIC
    INTERNAL PROPERTY Background AS LOGIC AUTO GET SET
    INTERNAL PROPERTY QueueDecreased AS Action<INT,INT>? AUTO GET SET
    INTERNAL PROPERTY ToneChanged AS Action<BasicSpeakerTone?>? AUTO GET SET

    INTERNAL CONSTRUCTOR(source AS TimeProvider, sink AS IBasicAudioSink?)
        _source := source
        _started := source:GetTimestamp()
        _sink := sink
    END CONSTRUCTOR

    PRIVATE PROPERTY ElapsedTicks AS INT64 => _source:GetElapsedTime(_started,_source:GetTimestamp()):Ticks

    INTERNAL METHOD Advance() AS VOID
        VAR now := ElapsedTicks
        DO WHILE _active != NULL .AND. !_active:Indefinite .AND. now >= _activeEnd
            IF _pending:Count == 0
                _active := NULL
                ToneChanged?:Invoke(NULL)
                EXIT
            ENDIF
            VAR previous := _pending:Count
            StartTone(_pending:Dequeue(),_activeEnd)
            IF Background
                QueueDecreased?:Invoke(previous,_pending:Count)
            ENDIF
        ENDDO
    END METHOD

    PRIVATE METHOD StartTone(tone AS BasicSpeakerTone, startTicks AS INT64) AS VOID
        _active := tone
        _activeEnd := IIF(tone:Indefinite,Int64.MaxValue,startTicks+tone:Duration:Ticks)
        _portTone := FALSE
        ToneChanged?:Invoke(tone)
    END METHOD

    INTERNAL METHOD QueueLength() AS INT
        Advance()
        RETURN IIF(Background,_pending:Count,0)
    END METHOD

    INTERNAL METHOD BeginPlay() AS VOID
        Advance()
        IF _active != NULL .AND. _active:Indefinite
            Stop()
        ENDIF
    END METHOD

    INTERNAL METHOD Enqueue(tone AS BasicSpeakerTone, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        BeginPlay()
        DO WHILE _pending:Count >= Capacity
            cancellation.ThrowIfCancellationRequested()
            cancellation:WaitHandle:WaitOne(1)
            Advance()
        ENDDO
        AddTone(tone)
    END METHOD

    PRIVATE METHOD AddTone(tone AS BasicSpeakerTone) AS VOID
        IF _active == NULL
            StartTone(tone,ElapsedTicks)
        ELSE
            _pending:Enqueue(tone)
        ENDIF
        _sink?:Submit(tone)
    END METHOD

    // BEL during screen editing is non-blocking, even if a background
    // program has filled its queue.
    INTERNAL METHOD RingBell() AS VOID
        IF _disposed
            RETURN
        ENDIF
        Advance()
        IF _pending:Count < Capacity .AND. (_active == NULL .OR. !_active:Indefinite)
            AddTone(BasicSpeakerTone{800,TimeSpan.FromMilliseconds(250)})
        ENDIF
    END METHOD

    INTERNAL METHOD Beep(cancellation AS CancellationToken) AS VOID
        // GWSTS BEEPS passes foreground mode directly to DONOTE, leaving
        // MMODE unchanged. Finish the preceding finite tones first.
        WaitForDrain(cancellation)
        Enqueue(BasicSpeakerTone{800,TimeSpan.FromMilliseconds(250)},cancellation)
        WaitForDrain(cancellation)
    END METHOD

    INTERNAL METHOD Sound(frequency AS INT, duration AS BasicMbf, cancellation AS CancellationToken) AS VOID
        VAR ticks := duration:AsDouble()
        IF ticks == 0
            Stop()
            RETURN
        ENDIF
        IF frequency < 37 .OR. frequency > 32767 .OR. Math.Abs(ticks) > 65535
            THROW BasicRuntimeException{5}
        ENDIF
        BeginPlay()
        IF !Background
            WaitForDrain(cancellation)
        ENDIF
        // GWSTS SOUNL4 multiplies in single precision, then FRQINT
        // rounds the duration to 2.5 ms units.
        VAR units := Math.Round(duration:Multiply(BasicMbf.FromDouble(22,24)):AsDouble(),MidpointRounding.AwayFromZero)
        VAR indefinite := units <= 0
        VAR milliseconds := IIF(indefinite,0,units*2.5)
        Enqueue(BasicSpeakerTone{IIF(frequency == 32767,0,frequency),TimeSpan.FromMilliseconds(milliseconds),indefinite},cancellation)
    END METHOD

    INTERNAL METHOD WaitForDrain(cancellation AS CancellationToken) AS VOID
        Advance()
        DO WHILE _active != NULL .AND. !_active:Indefinite
            cancellation.ThrowIfCancellationRequested()
            cancellation:WaitHandle:WaitOne(1)
            Advance()
        ENDDO
    END METHOD

    INTERNAL METHOD Stop() AS VOID
        _pending:Clear()
        _active := NULL
        _portTone := FALSE
        _sink?:Reset()
        ToneChanged?:Invoke(NULL)
    END METHOD

    // The programmable timer drives the same speaker as SOUND and PLAY.
    // Register writes replace the scheduled tones without reprogramming the
    // caller's timer registers through the high-level tone notification.
    INTERNAL METHOD ApplyPortTone(frequency AS INT, enabled AS LOGIC) AS VOID
        IF enabled .AND. _portTone .AND. _active != NULL .AND. _active:Frequency == frequency
            RETURN
        ENDIF
        IF !enabled .AND. _active == NULL .AND. _pending:Count == 0
            RETURN
        ENDIF
        _pending:Clear()
        _active := NULL
        _portTone := enabled
        _sink?:Reset()
        IF enabled
            _active := BasicSpeakerTone{frequency,TimeSpan.Zero,TRUE}
            _activeEnd := Int64.MaxValue
            _sink?:Submit(_active)
        ENDIF
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        IF !_disposed
            _disposed := TRUE
            TRY
                Stop()
            FINALLY
                _sink?:Dispose()
            END TRY
        ENDIF
    END METHOD
END CLASS
