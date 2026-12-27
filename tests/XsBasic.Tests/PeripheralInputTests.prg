USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS TestJoystickSource IMPLEMENTS IBasicJoystickSource
    PUBLIC METHOD Poll(deviceInput AS BasicPeripheralInput) AS VOID
        deviceInput:PostJoystick(0,20,220,TRUE,FALSE)
    END METHOD
END CLASS

PUBLIC CLASS PeripheralInputTests
    PRIVATE STATIC METHOD SessionWith(deviceInput AS BasicPeripheralInput, joystickFactory := NULL AS Func<IBasicJoystickSource>?) AS BasicSession
        VAR peripherals := BasicPeripheralOptions{NULL,NULL,256,NULL,NULL,deviceInput,joystickFactory}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripherals}
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD PenTracksCurrentAndLastDownPositionAndConsumesItsLatch() AS VOID
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR session := SessionWith(deviceInput)
        Submit(session,"IF PEN(0)<>0 OR PEN(3)<>0 THEN ERROR 5")
        Submit(session,"PEN ON")
        deviceInput:PostPen(40,56,8,6,TRUE)
        deviceInput:PostPen(72,88,12,10,FALSE)
        Submit(session,"IF PEN(0)<>-1 OR PEN(0)<>0 OR PEN(3)<>0 THEN ERROR 5")
        Submit(session,"IF PEN(1)<>40 OR PEN(2)<>56 OR PEN(6)<>8 OR PEN(7)<>6 THEN ERROR 5")
        Submit(session,"IF PEN(4)<>72 OR PEN(5)<>88 OR PEN(8)<>12 OR PEN(9)<>10 THEN ERROR 5")
        Submit(session,"PEN STOP")
        deviceInput:PostPen(2,3,1,1,TRUE)
        Submit(session,"IF PEN(3)<>-1 THEN ERROR 5")
        Submit(session,"PEN OFF:IF PEN(3)<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine("PRINT PEN(10)",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD JoystickAxesAndTriggerLatchesAreIndependentAndInjectable() AS VOID
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR session := SessionWith(deviceInput)
        Submit(session,"IF STICK(0)<>128 OR STICK(3)<>128 OR STRIG(0)<>0 THEN ERROR 5")
        deviceInput:PostJoystick(0,0,300,TRUE,TRUE)
        deviceInput:PostJoystick(1,80,160,TRUE,FALSE)
        deviceInput:PostJoystick(0,5,250,FALSE,TRUE)
        Submit(session,"IF STICK(0)<>5 OR STICK(1)<>250 OR STICK(2)<>80 OR STICK(3)<>160 THEN ERROR 5")
        Submit(session,"STRIG ON:IF STRIG(0)<>-1 OR STRIG(1)<>0 OR STRIG(0)<>0 THEN ERROR 5")
        Submit(session,"IF STRIG(2)<>-1 OR STRIG(3)<>-1 OR STRIG(4)<>-1 OR STRIG(5)<>-1 OR STRIG(6)<>0 THEN ERROR 5")
        Submit(session,"STRIG OFF")
        USING VAR driven := SessionWith(BasicPeripheralInput{},{ => TestJoystickSource{} })
        Submit(driven,"IF STICK(0)<>20 OR STICK(1)<>220 OR STRIG(0)<>-1 THEN ERROR 5")
        Assert.False(driven:SubmitLine("PRINT STICK(4)",CancellationToken.None))
        Submit(driven,"IF ERR<>5 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD RawKeyReleaseAndModifierEdgesDoNotBecomeBasicCharacters() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := BasicSession{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}}}
        keyboard:Post(BasicKeyStroke{0,30,0,0,0,TRUE,TRUE})
        keyboard:Post(BasicKeyStroke{0,42,1,0,2,FALSE,TRUE})
        keyboard:Post(BasicKeyStroke{65,30,1,0}:WithPhysicalMetadata(2))
        Submit(session,e"IF INKEY$<>\"A\" OR INKEY$<>\"\" THEN ERROR 5")
        keyboard:Pause()
        keyboard:Post(BasicKeyStroke{0,42,0,0,0,TRUE,TRUE})
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(20)}
        Assert.Throws<OperationCanceledException>({ => keyboard:WaitUntilReady(cancellation:Token) })
        keyboard:PostCharacter(66)
        keyboard:PostCharacter(67)
        Submit(session,e"IF INKEY$<>\"C\" THEN ERROR 5")
    END METHOD
END CLASS
