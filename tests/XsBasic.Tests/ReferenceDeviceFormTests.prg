USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ReferenceDeviceFormTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD AudioSession(clockSource AS TimeProvider, sink AS CapturingAudioSink) AS BasicSession
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{clockSource,NULL,256,NULL,{ => sink }}}
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
    END METHOD

    [Fact];
    PUBLIC METHOD PlayNumberedNoteLengthsAndIndependentArticulationRounding() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := AudioSession(PeripheralTestClock{},sink)
        // GWSTS PLYNUM joins PLYNU3 for the optional length. NOTTAB
        // specifies C# and Db as the same single-voice frequency.
        Submit(session,e"PLAY \"MBMLT120O2L4C#8D-8N25;8P8\"")
        Assert.Equal(4,sink:Tones:Count)
        Assert.Equal(277,sink:Tones[0]:Frequency)
        Assert.Equal(277,sink:Tones[1]:Frequency)
        Assert.Equal(262,sink:Tones[2]:Frequency)
        Assert.Equal(0,sink:Tones[3]:Frequency)
        FOREACH tone AS BasicSpeakerTone IN sink:Tones
            Assert.Equal(250.0,tone:Duration:TotalMilliseconds)
        NEXT
        Submit(session,e"PLAY \"MSL64T255C\":PLAY \"MNC\"")
        // Five 2.5 ms units. PLYNO6 and PLYNO7 truncate each part
        // separately, and do not enqueue a zero-length quiet interval.
        Assert.Equal(7,sink:Tones:Count)
        Assert.Equal(7.5,sink:Tones[4]:Duration:TotalMilliseconds)
        Assert.Equal(0,sink:Tones[5]:Frequency)
        Assert.Equal(2.5,sink:Tones[5]:Duration:TotalMilliseconds)
        Assert.Equal(10.0,sink:Tones[6]:Duration:TotalMilliseconds)
        Submit(session,e"Q%=8:PLAY \"MLT120L=Q%;C\":IF PLAY(255)<>7 THEN ERROR 5")
        Assert.Equal(250.0,sink:Tones[7]:Duration:TotalMilliseconds)
        Submit(session,"SOUND 0,0")
    END METHOD

    [Fact];
    PUBLIC METHOD PlayAcceptsSingleSeparatorsAndNumericLiteralNoteLengths() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := AudioSession(PeripheralTestClock{},sink)
        // PLYNU3 and VALSC2 accept literal overrides, including the
        // continuation after the terminated numeric note argument.
        Submit(session,e"QL%=8:NN%=25:PLAY \"MB;ML;T++120;L=Q L%;C0;\"")
        Submit(session,e"PLAY \"N=N N%;8;P--8.\"")
        Submit(session,e"PLAY \"L=\"+VARPTR$(QL%)+\";P8\"")
        Assert.Equal(4,sink:Tones:Count)
        Assert.Equal(1047,sink:Tones[0]:Frequency)
        Assert.Equal(262,sink:Tones[1]:Frequency)
        Assert.Equal(250.0,sink:Tones[0]:Duration:TotalMilliseconds)
        Assert.Equal(250.0,sink:Tones[1]:Duration:TotalMilliseconds)
        Assert.Equal(0,sink:Tones[2]:Frequency)
        Assert.Equal(375.0,sink:Tones[2]:Duration:TotalMilliseconds)
        Assert.Equal(250.0,sink:Tones[3]:Duration:TotalMilliseconds)
    END METHOD

    [Theory];
    [InlineData("C=Q%;")];
    [InlineData("N25;=Q%;")];
    [InlineData("MB;;L4")];
    [InlineData("L8;;")];
    [InlineData("L=Q%;;P8")];
    [InlineData("N25;;8")];
    [InlineData(";ML")];
    [InlineData("XA$;;")];
    PUBLIC METHOD PlayRejectsVariableNoteLengthsAndRepeatedSeparators(source AS STRING) AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := AudioSession(PeripheralTestClock{},sink)
        Submit(session,e"Q%=8:A$=\"P8\":PLAY \"MB\"")
        Assert.False(session:SubmitLine("PLAY "+e"\""+source+e"\"",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD PlayRejectsRawVariablePointerAsNoteLength() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := AudioSession(PeripheralTestClock{},sink)
        Submit(session,e"Q%=8:PLAY \"MB\"")
        Assert.False(session:SubmitLine(e"PLAY \"C=\"+VARPTR$(Q%)",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD SoundUsesSinglePrecisionDurationAndIntegerRounding() AS VOID
        VAR sink := CapturingAudioSink{}
        USING VAR session := AudioSession(PeripheralTestClock{},sink)
        Submit(session,e"PLAY \"MB\":SOUND 400,.75")
        Assert.Equal(42.5,sink:Tones[0]:Duration:TotalMilliseconds)
        Submit(session,"SOUND 0,0:SOUND 401,.0225")
        Assert.True(sink:Tones[1]:Indefinite)
        Submit(session,"SOUND 402,-1")
        Assert.True(sink:Tones[2]:Indefinite)
        Submit(session,"SOUND 32767,1")
        Assert.Equal(0,sink:Tones[3]:Frequency)
        Assert.Equal(55.0,sink:Tones[3]:Duration:TotalMilliseconds)
        Submit(session,"SOUND 0,0:IF PLAY(0)<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD EventSwitchFormsAndInvalidSelectorsAreRecognized() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Submit(session,"KEY(0) ON:KEY(0) STOP:KEY(0) OFF:KEY(20) ON:KEY(20) STOP:KEY(20) OFF")
        Submit(session,"COM(0) ON:COM(0) OFF:COM(1) ON:COM(1) STOP:COM(1) OFF:COM(2) ON:COM(2) STOP:COM(2) OFF")
        Submit(session,"PEN ON:PEN STOP:PEN OFF:STRIG ON:STRIG OFF:STRIG(0) ON:STRIG (0) STOP:STRIG(0) OFF")
        Submit(session,"STRIG(2) ON:STRIG(4) ON:STRIG(6) ON:STRIG(2) OFF:STRIG(4) OFF:STRIG(6) OFF")
        Submit(session,"PLAY ON:PLAY STOP:PLAY OFF:TIMER ON:TIMER STOP:TIMER OFF")
        FOREACH source AS STRING IN <STRING>{"KEY(21) ON","COM(3) OFF","STRIG(1) ON","PRINT PEN(10)","PRINT STICK(4)","PRINT STRIG(8)","PRINT PLAY(256)","ON KEY(0) GOSUB 10","ON COM(0) GOSUB 10","ON PLAY(0) GOSUB 10","ON TIMER(.5) GOSUB 10","KEY 15,CHR$(0)+CHR$(30)+CHR$(0)"}
            Assert.False(session:SubmitLine(source,CancellationToken.None),source)
            Submit(session,"IF ERR<>5 THEN ERROR 5")
        NEXT
        Submit(session,e"KEY 15,CHR$(0)+CHR$(30):KEY 15,CHR$(0):KEY 15,\"\"")
    END METHOD

    [Fact];
    PUBLIC METHOD StoppedKeyAndSecondComEventsAreDeliveredWhenReenabled() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(2,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
        VAR peripherals := BasicPeripheralOptions{PeripheralTestClock{},NULL,16,endpoints}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
        USING VAR session := BasicSession{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}},BasicPrinters{},FALSE,options}
        Submit(session,e"10 IF N%<>0 OR A$<>\"\" THEN ERROR 5")
        Submit(session,"20 KEY(15) ON:COM(2) ON")
        Submit(session,e"30 IF N%<>1 OR A$<>\"Q\" OR INKEY$<>\"\" THEN ERROR 5")
        Submit(session,"40 END")
        Submit(session,"100 N%=N%+1:KEY(15) OFF:RETURN")
        Submit(session,"200 A$=INPUT$(1,2):COM(2) OFF:RETURN")
        Submit(session,"KEY 15,CHR$(0)+CHR$(30):ON KEY(15) GOSUB 100:KEY(15) ON:KEY(15) STOP")
        Submit(session,e"OPEN \"COM2:9600,N,8,1,BIN\" AS 2:ON COM(2) GOSUB 200:COM(2) ON:COM(2) STOP:PRINT #2,\"Q\";")
        keyboard:Post(BasicKeyStroke{65,30,0,0})
        Submit(session,"GOTO 10")
        Submit(session,e"IF N%<>1 OR A$<>\"Q\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD StoppedPlayAndPhysicalEventLatchesQueueUntilOn() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR sink := CapturingAudioSink{}
        VAR deviceInput := BasicPeripheralInput{}
        VAR peripherals := BasicPeripheralOptions{clockSource,NULL,256,NULL,{ => sink },deviceInput}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"10 IF O$<>\"\" THEN ERROR 5")
        Submit(session,"20 PEN ON:STRIG(6) ON:PLAY ON")
        Submit(session,e"30 IF O$<>\"PJM\" THEN ERROR 5")
        Submit(session,"40 END")
        Submit(session,e"100 O$=O$+\"P\":PEN OFF:RETURN")
        Submit(session,e"200 O$=O$+\"J\":STRIG(6) OFF:RETURN")
        Submit(session,e"300 O$=O$+\"M\":PLAY OFF:RETURN")
        Submit(session,"ON PEN GOSUB 100:PEN ON:PEN STOP:ON STRIG(6) GOSUB 200:STRIG(6) ON:STRIG(6) STOP")
        Submit(session,e"ON PLAY(1) GOSUB 300:PLAY ON:PLAY STOP:PLAY \"MBMLT120O2L4CD\"")
        deviceInput:PostPen(12,13,2,2,TRUE)
        deviceInput:PostJoystick(1,128,128,FALSE,TRUE)
        clockSource:Advance(500)
        Submit(session,"GOTO 10")
        Submit(session,e"IF O$<>\"PJM\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiSerialEofWaitsForInputAndKeepsTheBackedUpByte() AS VOID
        VAR options := BasicHostOptions{<STRING>{"--com1","loopback","/C:16"}}:SessionOptions
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"OPEN \"COM1:9600,N,8,1,ASC\" AS 1")
        USING VAR cancellation := CancellationTokenSource{50}
        // GIOCOM COMEOF explicitly blocks for ASCII, with a backed-up byte.
        Assert.False(session:SubmitLine("A%=EOF(1)",cancellation:Token))
        Submit(session,e"PRINT #1,\"A\"+CHR$(26)+\"B\";")
        Submit(session,"IF EOF(1)<>0 OR EOF(1)<>0 OR LOC(1)<>3 THEN ERROR 5")
        Submit(session,e"IF INPUT$(1,#1)<>\"A\" OR EOF(1)<>-1 OR EOF(1)<>-1 THEN ERROR 5")
        Submit(session,"CLOSE")
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:IF EOF(1)<>-1 THEN ERROR 5")
        Submit(session,e"PRINT #1,\"AB\";:IF LOC(1)<>2 OR LOF(1)<>14 OR EOF(1)<>0 THEN ERROR 5")
        // COMLOC/COMLOF use MAKINT. RANDOMIZE mixes an integer's word
        // differently from a floating argument, exposing the result type.
        Submit(session,"RANDOMIZE LOC(1):IF MKS$(RND)<>CHR$(92)+CHR$(243)+CHR$(80)+CHR$(128) THEN ERROR 5")
        Submit(session,e"CLEAR:OPEN \"COM1:9600,N,8,1,BIN\" AS 1:PRINT #1,\"AB\";")
        Submit(session,"RANDOMIZE LOF(1):IF MKS$(RND)<>CHR$(92)+CHR$(95)+CHR$(49)+CHR$(128) THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD SerialGetPutDefaultToTheFieldRecordLength() AS VOID
        VAR options := BasicHostOptions{<STRING>{"--com2","loopback","/C:16"}}:SessionOptions
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"OPEN \"R\",#2,\"COM2:9600,N,8,1,BIN\",2:FIELD #2,2 AS R$")
        Submit(session,e"LSET R$=\"CD\":PUT #2:IF LOC(2)<>2 THEN ERROR 5")
        Submit(session,e"LSET R$=\"  \":GET #2:IF R$<>\"CD\" OR EOF(2)<>-1 THEN ERROR 5")
        Submit(session,"CLOSE #2")
    END METHOD

    [Fact];
    PUBLIC METHOD ExplicitSerialTransferRetainsBytesAfterFinalSyntaxError() AS VOID
        VAR options := BasicHostOptions{<STRING>{"--com2","loopback","/C:16"}}:SessionOptions
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        VAR cancel := CancellationToken.None
        Submit(session,e"OPEN \"R\",#2,\"COM2:9600,N,8,1,BIN\",4:FIELD #2,4 AS R$")
        Submit(session,e"LSET R$=\"ABCD\"")
        Assert.False(session:SubmitLine("PUT #2,2 PRINT",cancel))
        Submit(session,"IF LOC(2)<>2 THEN ERROR 5")
        Submit(session,e"LSET R$=\"WXYZ\"")
        Assert.False(session:SubmitLine("GET #2,2 PRINT",cancel))
        Submit(session,e"IF R$<>\"ABYZ\" OR LOC(2)<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine("PUT #2 PRINT",cancel))
        Submit(session,"IF LOC(2)<>0 THEN ERROR 5")
        Submit(session,"CLOSE #2")
    END METHOD
END CLASS
