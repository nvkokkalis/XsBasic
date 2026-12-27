USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS PeripheralPortTests
    PRIVATE STATIC METHOD SessionWith(clockSource AS TimeProvider, keyboard AS BasicKeyboardQueue, deviceInput AS BasicPeripheralInput, printers AS BasicPrinters, sink := NULL AS CapturingAudioSink?, serial := FALSE AS LOGIC, secondSerial := FALSE AS LOGIC) AS BasicSession
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        IF serial
            endpoints:Add(1,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
        ENDIF
        IF secondSerial
            endpoints:Add(2,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
        ENDIF
        LOCAL audioFactory := NULL AS Func<IBasicAudioSink>?
        IF sink != NULL
            audioFactory := { => sink }
        ENDIF
        VAR peripherals := BasicPeripheralOptions{clockSource,NULL,16,endpoints,audioFactory,deviceInput}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
        RETURN BasicSession{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}},printers,FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD KeyboardPortAndBiosRingShareUnexpandedKeystrokes() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{},BasicPrinters{})
        keyboard:Post(BasicKeyStroke{65,30,1,0,98,FALSE,FALSE})
        keyboard:Post(BasicKeyStroke{0,30,0,0,96,TRUE,TRUE})
        Submit(session,"DEF SEG=0:IF INP(&H60)<>158 OR PEEK(&H417)<>96 THEN ERROR 5")
        // IBM BIOS data area uses 16 scan/character words at 40:1Eh.
        Submit(session,"IF PEEK(&H41A)<>30 OR PEEK(&H41C)<>32 OR PEEK(&H41E)<>65 OR PEEK(&H41F)<>30 THEN ERROR 5")
        Submit(session,"IF PEEK(&H480)<>30 OR PEEK(&H482)<>62 THEN ERROR 5")
        Submit(session,e"IF INKEY$<>\"A\" OR PEEK(&H41A)<>PEEK(&H41C) THEN ERROR 5")
        FOR VAR index := 1 UPTO 20
            keyboard:Post(BasicKeyStroke{66,48,0,0})
        NEXT
        Submit(session,"IF INP(&H60)<>48 THEN ERROR 5")
        Submit(session,e"IF INPUT$(20)<>STRING$(20,\"B\") THEN ERROR 5")
        keyboard:PostCharacter(67)
        keyboard:PostCharacter(68)
        Submit(session,"POKE &H41A,PEEK(&H41C)")
        Submit(session,e"IF INKEY$<>\"\" THEN ERROR 5")
        // Guest ring insertion follows the same path as an ordinary key.
        Submit(session,"P%=PEEK(&H41C):POKE &H400+P%,69:POKE &H401+P%,18:POKE &H41C,30+(P%-28) MOD 32")
        Submit(session,e"IF INKEY$<>\"E\" THEN ERROR 5")
        Submit(session,"POKE &H417,128:IF PEEK(&H417)<>128 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD GamePortUsesIbmAxisOrderAndActiveLowButtonsWithoutClearingEdges() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,deviceInput,BasicPrinters{})
        deviceInput:PostJoystick(0,1,128,TRUE,FALSE)
        deviceInput:PostJoystick(1,254,64,FALSE,TRUE)
        Submit(session,"IF INP(&H201)<>96 OR STICK(2)<>254 THEN ERROR 5")
        Submit(session,"OUT &H201,0:IF INP(&H201)<>111 THEN ERROR 5")
        clockSource:Advance(1)
        Submit(session,"IF INP(&H201)<>100 THEN ERROR 5")
        clockSource:Advance(1)
        Submit(session,"IF INP(&H201)<>96 OR STRIG(0)<>-1 OR STRIG(7)<>-1 THEN ERROR 5")
        Submit(session,"WAIT &H201,&H10,&H10")
        deviceInput:PostJoystick(0,1,128,FALSE,FALSE)
        deviceInput:PostJoystick(1,254,64,FALSE,FALSE)
        Submit(session,"IF INP(&H201)<>240 THEN ERROR 5")
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(50)}
        Assert.False(session:SubmitLine("WAIT &H201,1",cancellation:Token))
        Submit(session,"IF INP(&H1234)<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ProgrammableTimerAndBasicSoundUseTheSameSpeaker() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR sink := CapturingAudioSink{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{},BasicPrinters{},sink)
        Submit(session,"OUT &H43,&H34:OUT &H40,0:OUT &H40,1:OUT &H43,0:IF INP(&H40)<>0 OR INP(&H40)<>1 THEN ERROR 5")
        Submit(session,"OUT &H43,&HB6:OUT &H42,&H34:OUT &H42,&H12:OUT &H43,&H80")
        Submit(session,"IF INP(&H42)<>52 OR INP(&H42)<>18 THEN ERROR 5")
        Submit(session,"OUT &H61,3:IF (INP(&H61) AND 3)<>3 THEN ERROR 5")
        Assert.Single(sink:Tones)
        Assert.Equal(256,sink:Tones[0]:Frequency)
        Assert.True(sink:Tones[0]:Indefinite)
        clockSource:Advance(1)
        Submit(session,"OUT &H43,0:IF INP(&H40)<>87 OR INP(&H40)<>0 THEN ERROR 5")
        Submit(session,"OUT &H43,&H80:L%=INP(&H42):WAIT &H61,32")
        clockSource:Advance(2)
        Submit(session,"IF L%<>226 OR INP(&H42)<>8 OR (INP(&H61) AND 32)<>0 THEN ERROR 5")
        Submit(session,"OUT &H61,0:IF (INP(&H61) AND 3)<>0 THEN ERROR 5")
        Assert.True(sink:ResetCount > 0)
        Submit(session,"SOUND 440,.01:OUT &H43,&H80:IF (INP(&H61) AND 3)<>3 OR INP(&H42)<>152 OR INP(&H42)<>10 THEN ERROR 5")
        Assert.Equal(440,sink:Tones[1]:Frequency)
        Submit(session,"SOUND 0,0:IF (INP(&H61) AND 3)<>0 OR PLAY(0)<>0 THEN ERROR 5")
        // BCD load and a two-byte latch also work with the speaker gated off.
        Submit(session,"OUT &H43,&HB7:OUT &H42,&H34:OUT &H42,&H12:OUT &H43,&H80:IF INP(&H42)<>52 OR INP(&H42)<>18 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD BiosTicksFollowVirtualTimeAndGuestTickWrites() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{},BasicPrinters{})
        Submit(session,e"DATE$=\"2/29/24\":TIME$=\"23:59:59.95\":DEF SEG=0")
        Submit(session,"IF PEEK(&H470)<>0 OR PEEK(&H46E)<>&H18 THEN ERROR 5")
        clockSource:Advance(50)
        Submit(session,"IF PEEK(&H46C)<>0 OR PEEK(&H46D)<>0 OR PEEK(&H46E)<>0 OR PEEK(&H470)<>1 THEN ERROR 5")
        Submit(session,e"POKE &H470,0:POKE &H46C,19:IF TIME$<>\"00:00:01\" OR PEEK(&H46C)<>19 OR PEEK(&H470)<>0 THEN ERROR 5")
        clockSource:Advance(1000)
        Submit(session,"IF PEEK(&H46C)<>37 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD UartAndParallelRegistersShareFileStreamsAndReportBiosAddresses() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{},printers,NULL,TRUE)
        Submit(session,"DEF SEG=0:IF PEEK(&H400)<>&HF8 OR PEEK(&H401)<>3 OR PEEK(&H402)<>0 OR PEEK(&H411)<>&HD2 THEN ERROR 5")
        Submit(session,"IF PEEK(&H408)<>&H78 OR PEEK(&H409)<>3 OR PEEK(&H40B)<>2 OR PEEK(&H40C)<>&HBC THEN ERROR 5")
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        Submit(session,"IF INP(&H3FD)<>&H60 OR (INP(&H3FE) AND &HF0)<>&HB0 THEN ERROR 5")
        Submit(session,"OUT &H3FB,&H83:IF INP(&H3F8)<>12 OR INP(&H3F9)<>0 THEN ERROR 5")
        Submit(session,"OUT &H3F8,24:IF INP(&H3F8)<>24 THEN ERROR 5")
        Submit(session,"OUT &H3FB,3:OUT &H3F8,65:WAIT &H3FD,1:IF LOC(1)<>1 THEN ERROR 5")
        Submit(session,e"IF INPUT$(1,1)<>\"A\" OR INP(&H3FD)<>&H60 THEN ERROR 5")
        Submit(session,e"PRINT #1,\"BC\";:IF INP(&H3F8)<>66 OR LOC(1)<>1 OR INP(&H3F8)<>67 THEN ERROR 5")
        Submit(session,"CLOSE:OUT &H3F8,90:IF INP(&H3F8)<>0 OR INP(&H2FD)<>0 THEN ERROR 5")
        Submit(session,"OUT &H378,81:OUT &H37A,13:OUT &H37A,13:OUT &H37A,12:WAIT &H379,128")
        Submit(session,"OUT &H378,128:OUT &H37A,13:OUT &H37A,12")
        Submit(session,e"LPRINT \"Z\"")
        Assert.Equal(<BYTE>{81,128,90,13,10},printers:GetPort(1):GetBytes())
        Submit(session,"OUT &H278,82:OUT &H27A,13:OUT &H27A,12")
        Assert.Equal(<BYTE>{82},printers:GetPort(2):GetBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD BiosConfigurationIsWritableRamWithIndependentInstalledPorts() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{},printers,NULL,TRUE)
        // IBM BIOS equipment, base-memory size and I/O address words are
        // RAM. Changing them does not relocate the actual installed ports.
        Submit(session,"DEF SEG=&H40:IF PEEK(&H13)+256*PEEK(&H14)<>640 OR PEEK(&H10)<>&H20 OR PEEK(&H11)<>&HD2 THEN ERROR 5")
        Submit(session,"WIDTH 40:IF PEEK(&H10)<>&H20 THEN ERROR 5")
        Submit(session,"POKE 0,42:POKE 1,1:POKE 16,85:POKE 17,3:POKE 19,100:POKE 20,0:POKE &H80,32:POKE &H82,60")
        Submit(session,"SCREEN 7:IF PEEK(0)<>42 OR PEEK(1)<>1 OR PEEK(16)<>85 OR PEEK(17)<>3 OR PEEK(19)<>100 OR PEEK(20)<>0 THEN ERROR 5")
        Submit(session,"IF PEEK(&H80)<>32 OR PEEK(&H82)<>60 THEN ERROR 5")
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:OUT &H3F8,65:IF INPUT$(1,1)<>\"A\" THEN ERROR 5")
        Submit(session,"CLOSE:OUT &H378,81:OUT &H37A,13:OUT &H37A,12")
        Assert.Equal(<BYTE>{81},printers:GetPort(1):GetBytes())
        // The modeled ring remains at its nominal sixteen-word capacity.
        keyboard:PostCharacter(90)
        Submit(session,e"IF INKEY$<>\"Z\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD TheSecondUartAndThirdPrinterUseIndependentGuestDevices() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{},printers,NULL,TRUE,TRUE)
        Submit(session,"DEF SEG=0:IF PEEK(&H402)<>&HF8 OR PEEK(&H403)<>2 OR PEEK(&H411)<>&HD4 THEN ERROR 5")
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:OPEN \"COM2:9600,N,8,1,BIN\" AS 2")
        Submit(session,"OUT &H3F8,65:OUT &H2F8,66:IF INP(&H3FD)<>&H61 OR INP(&H2FD)<>&H61 THEN ERROR 5")
        Submit(session,e"IF INPUT$(1,1)<>\"A\" OR INPUT$(1,2)<>\"B\" THEN ERROR 5")
        Submit(session,"CLOSE:OUT &H3BC,80:OUT &H3BE,13:OUT &H3BE,12")
        Assert.Empty(printers:GetPort(1):GetBytes())
        Assert.Equal(<BYTE>{80},printers:GetPort(3):GetBytes())
    END METHOD

    [Fact];
    PUBLIC METHOD MonochromeAdapterPrinterIsTheFirstBiosPrinter() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Mda},printers}
        Submit(session,"DEF SEG=0:IF PEEK(&H408)<>&HBC OR PEEK(&H409)<>3 THEN ERROR 5")
        Submit(session,"OUT &H3BC,80:OUT &H3BE,13:OUT &H3BE,12")
        Assert.Equal(<BYTE>{80},printers:GetPort(1):GetBytes())
    END METHOD
END CLASS
