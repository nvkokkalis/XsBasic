USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS CapturingAudioSink IMPLEMENTS IBasicAudioSink
    PUBLIC PROPERTY Tones AS List<BasicSpeakerTone> AUTO GET := List<BasicSpeakerTone>{}
    PUBLIC PROPERTY ResetCount AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY Closed AS LOGIC AUTO GET PRIVATE SET

    PUBLIC METHOD Submit(tone AS BasicSpeakerTone) AS VOID
        Tones:Add(tone)
    END METHOD

    PUBLIC METHOD Reset() AS VOID
        ResetCount++
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Closed := TRUE
    END METHOD
END CLASS

INTERNAL SEALED CLASS AdvancingSoundClock INHERIT TimeProvider
    PRIVATE _ticks AS INT64
    PUBLIC OVERRIDE PROPERTY TimestampFrequency AS INT64 => TimeSpan.TicksPerSecond

    PUBLIC OVERRIDE METHOD GetTimestamp() AS INT64
        RETURN Interlocked.Add(REF _ticks,25*TimeSpan.TicksPerMillisecond)
    END METHOD
END CLASS

PUBLIC CLASS SoundTests
    PRIVATE STATIC METHOD SessionWith(clockSource AS TimeProvider, sink AS CapturingAudioSink) AS BasicSession
        VAR peripherals := BasicPeripheralOptions{clockSource,NULL,256,NULL,{ => sink }}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD PlayUsesOriginalNoteTableTimingAndAnIndependentBackgroundQueue() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR sink := CapturingAudioSink{}
        USING VAR session := SessionWith(clockSource,sink)
        Submit(session,e"PLAY \"MBT120O2L4MLCD\":IF PLAY(0)<>1 THEN ERROR 5")
        Assert.Equal(2,sink:Tones:Count)
        Assert.Equal(262,sink:Tones[0]:Frequency)
        Assert.Equal(294,sink:Tones[1]:Frequency)
        Assert.Equal(500.0,sink:Tones[0]:Duration:TotalMilliseconds)
        clockSource:Advance(500)
        Submit(session,"IF PLAY(0)<>0 THEN ERROR 5")
        clockSource:Advance(500)
        Submit(session,e"PLAY \"MNO2C.\"")
        Assert.Equal(262,sink:Tones[2]:Frequency)
        Assert.Equal(655.0,sink:Tones[2]:Duration:TotalMilliseconds)
        Assert.Equal(0,sink:Tones[3]:Frequency)
        Assert.Equal(92.5,sink:Tones[3]:Duration:TotalMilliseconds)
        Submit(session,e"A$=\"MLL8N25\":PLAY \"X\"+VARPTR$(A$)")
        Assert.Equal(262,sink:Tones[4]:Frequency)
        Assert.Equal(250.0,sink:Tones[4]:Duration:TotalMilliseconds)
        Submit(session,"CLEAR:IF PLAY(0)<>0 THEN ERROR 5")
        Assert.True(sink:ResetCount > 0)
    END METHOD

    [Fact];
    PUBLIC METHOD PlayExecutesMacroBeforeTerminatorWhileSoundChecksItFirst() AS VOID
        // GWSTS PLAYS enters MACLNG before the final statement check.
        // SOUNDS explicitly calls EOSCHK before scheduling its duration.
        VAR sink := CapturingAudioSink{}
        USING VAR session := SessionWith(PeripheralTestClock{},sink)
        VAR cancel := CancellationToken.None
        Assert.False(session:SubmitLine(e"PLAY \"MBP1P1\" 123",cancel))
        Assert.Equal(2,sink:Tones:Count)
        Assert.Equal(0,sink:Tones[0]:Frequency)
        Assert.Equal(0,sink:Tones[1]:Frequency)
        Submit(session,"IF PLAY(0)<>1 OR ERR<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"SOUND 32767,1 \"X\"",cancel))
        Assert.Equal(2,sink:Tones:Count)
        Submit(session,"IF PLAY(0)<>1 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"PLAY \"T31\" 123",cancel))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD SoundSupportsIndefiniteTonesSilenceAndStopWithoutChangingGuestTime() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := SessionWith(PeripheralTestClock{},sink)
        Submit(session,e"PLAY \"MB\":SOUND 440,.01")
        Assert.Equal(440,sink:Tones[0]:Frequency)
        Assert.True(sink:Tones[0]:Indefinite)
        Submit(session,"SOUND 32767,1")
        Assert.Equal(0,sink:Tones[1]:Frequency)
        Assert.Equal(55.0,sink:Tones[1]:Duration:TotalMilliseconds)
        Assert.True(sink:ResetCount > 0)
        Submit(session,"SOUND 0,0:IF PLAY(0)<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine("SOUND 36,1",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"PLAY \"T31\"",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ForegroundAudioCanBeCancelledAndBellUsesTheSharedSink() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := SessionWith(PeripheralTestClock{},sink)
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(50)}
        Assert.False(session:SubmitLine("BEEP",cancellation:Token))
        Assert.Equal(800,sink:Tones[0]:Frequency)
        Assert.Equal(250.0,sink:Tones[0]:Duration:TotalMilliseconds)
        Assert.True(sink:ResetCount > 0)
        Submit(session,"PRINT CHR$(7);")
        Assert.Equal(800,sink:Tones[1]:Frequency)
        session:Dispose()
        Assert.True(sink:Closed)
    END METHOD

    [Fact];
    PUBLIC METHOD BeepDrainsForegroundToneWithoutChangingBackgroundMusicMode() AS VOID
        // GWSTS BEEPS loads AL=0 independently of the current MMODE.
        VAR sink := CapturingAudioSink{}
        USING VAR session := SessionWith(AdvancingSoundClock{},sink)
        Submit(session,e"PLAY \"MB\":SOUND 400,18:BEEP:IF PLAY(0)<>0 THEN ERROR 5")
        Assert.Equal(2,sink:Tones:Count)
        Assert.Equal(800,sink:Tones[1]:Frequency)
        Assert.Equal(250.0,sink:Tones[1]:Duration:TotalMilliseconds)
        Submit(session,"SOUND 400,18:SOUND 500,18:IF PLAY(0)<>1 THEN ERROR 5")
        Submit(session,"SOUND 400,0")
        // An indefinite background tone does not prevent a foreground beep.
        Submit(session,"SOUND 400,18:SOUND 500,.01:BEEP:IF PLAY(0)<>0 THEN ERROR 5")
        Assert.Equal(800,sink:Tones[sink:Tones:Count-1]:Frequency)
    END METHOD

    [Fact];
    PUBLIC METHOD SpeakerPcmPreservesPhaseAcrossBlocksAndSilentOutputOptions() AS VOID
        LOCAL phase := 0.0 AS REAL8
        VAR first := BasicSpeakerWaveform.Render(800,40,REF phase)
        VAR second := BasicSpeakerWaveform.Render(800,40,REF phase)
        LOCAL wholePhase := 0.0 AS REAL8
        VAR whole := BasicSpeakerWaveform.Render(800,80,REF wholePhase)
        Assert.Equal(whole[0 .. 40],first)
        Assert.Equal(whole[40 .. 80],second)
        Assert.Equal((INT16)4096,whole[0])
        Assert.Equal((INT16)(-4096),whole[40])
        Assert.Equal(INT16[]{80},BasicSpeakerWaveform.Render(0,80,REF phase))
        Assert.Null(BasicHostOptions{<STRING>{"--sound","off"},TRUE}:SessionOptions:Peripherals:AudioFactory)
        Assert.NotNull(BasicHostOptions{<STRING>{"--sound","on"}}:SessionOptions:Peripherals:AudioFactory)
    END METHOD
END CLASS
