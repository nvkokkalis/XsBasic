USING System
USING System.Collections.Concurrent
USING System.Runtime.InteropServices
USING System.Threading
NAMESPACE XsBasic.Core

// Render the modeled PC speaker as a modest-amplitude mono square wave.
// Phase is retained across PCM blocks so long tones have no block-edge gaps.
PUBLIC STATIC CLASS BasicSpeakerWaveform
    PUBLIC CONST SampleRate := 48000 AS INT

    PUBLIC STATIC METHOD Render(frequency AS INT, count AS INT, phase REF REAL8) AS INT16[]
        VAR samples := INT16[]{count}
        IF frequency <= 0 .OR. frequency >= SampleRate/2
            RETURN samples
        ENDIF
        VAR increment := (REAL8)frequency/SampleRate
        FOR VAR index := 0 UPTO count-1
            samples[index] := (INT16)IIF(phase < .5,4096,-4096)
            phase += increment
            phase -= Math.Floor(phase)
        NEXT
        RETURN samples
    END METHOD
END CLASS

[StructLayout(LayoutKind.Sequential,Pack := 2)];
INTERNAL STRUCT BasicWaveFormat
    PUBLIC FormatTag AS WORD
    PUBLIC Channels AS WORD
    PUBLIC SamplesPerSecond AS DWORD
    PUBLIC AverageBytesPerSecond AS DWORD
    PUBLIC BlockAlignment AS WORD
    PUBLIC BitsPerSample AS WORD
    PUBLIC ExtraSize AS WORD
END STRUCT

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicWaveHeader
    PUBLIC Data AS IntPtr
    PUBLIC BufferLength AS DWORD
    PUBLIC BytesRecorded AS DWORD
    PUBLIC UserData AS UIntPtr
    PUBLIC Flags AS DWORD
    PUBLIC Loops AS DWORD
    PUBLIC NextHeader AS IntPtr
    PUBLIC Reserved AS UIntPtr
END STRUCT

INTERNAL SEALED CLASS BasicAudioItem
    INTERNAL PROPERTY Tone AS BasicSpeakerTone AUTO GET
    INTERNAL PROPERTY Generation AS INT64 AUTO GET

    INTERNAL CONSTRUCTOR(tone AS BasicSpeakerTone, generation AS INT64)
        SELF:Tone := tone
        SELF:Generation := generation
    END CONSTRUCTOR
END CLASS

// The worker owns PCM buffer preparation and playback. The session owns
// timing and queue accounting, so driver latency cannot affect PLAY(n).
INTERNAL SEALED CLASS BasicWindowsAudioSink IMPLEMENTS IBasicAudioSink
    PRIVATE INITONLY _queue := BlockingCollection<BasicAudioItem>{64} AS BlockingCollection<BasicAudioItem>
    PRIVATE INITONLY _shutdown := CancellationTokenSource{} AS CancellationTokenSource
    PRIVATE INITONLY _handle AS IntPtr
    PRIVATE INITONLY _worker AS Thread?
    PRIVATE _generation AS INT64
    PRIVATE _disposed AS LOGIC

    [DllImport("winmm.dll",EntryPoint := "waveOutOpen")];
    PRIVATE STATIC EXTERN METHOD OpenWave(handle OUT IntPtr, device AS DWORD, format REF BasicWaveFormat, callbackAddress AS IntPtr, instance AS IntPtr, flags AS DWORD) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "waveOutPrepareHeader")];
    PRIVATE STATIC EXTERN METHOD PrepareHeader(handle AS IntPtr, header AS IntPtr, size AS DWORD) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "waveOutWrite")];
    PRIVATE STATIC EXTERN METHOD WriteWave(handle AS IntPtr, header AS IntPtr, size AS DWORD) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "waveOutUnprepareHeader")];
    PRIVATE STATIC EXTERN METHOD UnprepareHeader(handle AS IntPtr, header AS IntPtr, size AS DWORD) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "waveOutReset")];
    PRIVATE STATIC EXTERN METHOD ResetWave(handle AS IntPtr) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "waveOutClose")];
    PRIVATE STATIC EXTERN METHOD CloseWave(handle AS IntPtr) AS DWORD

    INTERNAL CONSTRUCTOR(required AS LOGIC)
        _handle := IntPtr.Zero
        IF OperatingSystem.IsWindows()
            VAR format := BasicWaveFormat{}
            format:FormatTag := 1
            format:Channels := 1
            format:SamplesPerSecond := BasicSpeakerWaveform.SampleRate
            format:AverageBytesPerSecond := BasicSpeakerWaveform.SampleRate*2
            format:BlockAlignment := 2
            format:BitsPerSample := 16
            IF OpenWave(OUT VAR handle,UInt32.MaxValue,REF format,IntPtr.Zero,IntPtr.Zero,0) == 0
                _handle := handle
            ENDIF
        ENDIF
        IF _handle == IntPtr.Zero
            IF required
                _queue:Dispose()
                _shutdown:Dispose()
                THROW ArgumentException{"The Windows audio output device is unavailable."}
            ENDIF
            RETURN
        ENDIF
        _worker := Thread{{ => Pump() }}
        _worker:IsBackground := TRUE
        _worker:Start()
    END CONSTRUCTOR

    PUBLIC METHOD Submit(tone AS BasicSpeakerTone) AS VOID
        IF _handle == IntPtr.Zero .OR. _disposed .OR. !_worker:IsAlive
            RETURN
        ENDIF
        VAR item := BasicAudioItem{tone,Interlocked.CompareExchange(REF _generation,(INT64)0,(INT64)0)}
        IF !_queue:TryAdd(item)
            // A stalled host driver cannot hold up the BASIC interpreter.
            _queue:TryTake(OUT NULL)
            _queue:TryAdd(item)
        ENDIF
    END METHOD

    PUBLIC METHOD Reset() AS VOID
        Interlocked.Increment(REF _generation)
        DO WHILE _queue:TryTake(OUT NULL)
            NOP
        ENDDO
    END METHOD

    PRIVATE METHOD IsCurrent(item AS BasicAudioItem) AS LOGIC
        RETURN !_shutdown:IsCancellationRequested .AND. item:Generation == Interlocked.CompareExchange(REF _generation,(INT64)0,(INT64)0)
    END METHOD

    PRIVATE METHOD Pump() AS VOID
        TRY
            DO WHILE !_shutdown:IsCancellationRequested
                IF _queue:TryTake(OUT VAR item,100,_shutdown:Token) .AND. IsCurrent(item)
                    Play(item)
                ENDIF
            ENDDO
        CATCH AS OperationCanceledException WHEN _shutdown:IsCancellationRequested
            NOP
        CATCH AS ExternalException
            // Timing remains modeled when the host device fails during I/O.
            NOP
        FINALLY
            ResetWave(_handle)
            CloseWave(_handle)
        END TRY
    END METHOD

    PRIVATE METHOD Play(item AS BasicAudioItem) AS VOID
        VAR tone := item:Tone
        LOCAL remaining AS INT64
        remaining := (INT64)Math.Round(tone:Duration:TotalSeconds*BasicSpeakerWaveform.SampleRate)
        LOCAL phase := 0.0 AS REAL8
        DO WHILE IsCurrent(item) .AND. (tone:Indefinite .OR. remaining > 0)
            VAR count := IIF(tone:Indefinite,2048,(INT)Math.Min(remaining,(INT64)2048))
            VAR samples := BasicSpeakerWaveform.Render(tone:Frequency,count,REF phase)
            IF !PlayBuffer(item,samples)
                RETURN
            ENDIF
            remaining -= count
        ENDDO
    END METHOD

    PRIVATE METHOD PlayBuffer(item AS BasicAudioItem, samples AS INT16[]) AS LOGIC
        VAR data := Marshal.AllocHGlobal(samples:Length*2)
        VAR size := (DWORD)Marshal.SizeOf<BasicWaveHeader>()
        VAR headerPointer := Marshal.AllocHGlobal((INT)size)
        VAR prepared := FALSE
        TRY
            Marshal.Copy(samples,0,data,samples:Length)
            VAR header := BasicWaveHeader{}
            header:Data := data
            header:BufferLength := (DWORD)(samples:Length*2)
            Marshal.StructureToPtr(header,headerPointer,FALSE)
            prepared := PrepareHeader(_handle,headerPointer,size) == 0
            IF !prepared .OR. WriteWave(_handle,headerPointer,size) != 0
                RETURN FALSE
            ENDIF
            DO WHILE (Marshal.PtrToStructure<BasicWaveHeader>(headerPointer):Flags & 1) == 0
                IF !IsCurrent(item)
                    ResetWave(_handle)
                    RETURN FALSE
                ENDIF
                _shutdown:Token:WaitHandle:WaitOne(1)
            ENDDO
            RETURN TRUE
        FINALLY
            IF prepared
                DO WHILE UnprepareHeader(_handle,headerPointer,size) == 33
                    ResetWave(_handle)
                    Thread.Sleep(1)
                ENDDO
            ENDIF
            Marshal.FreeHGlobal(headerPointer)
            Marshal.FreeHGlobal(data)
        END TRY
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        IF _disposed
            RETURN
        ENDIF
        _disposed := TRUE
        _shutdown:Cancel()
        Reset()
        _queue:CompleteAdding()
        _worker?:Join()
        _queue:Dispose()
        _shutdown:Dispose()
    END METHOD
END CLASS
