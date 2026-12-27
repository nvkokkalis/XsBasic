USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS EventTests
    PRIVATE STATIC METHOD SessionWith(clockSource AS TimeProvider, keyboard AS BasicKeyboardQueue, deviceInput AS BasicPeripheralInput, serial := FALSE AS LOGIC) AS BasicSession
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        IF serial
            endpoints:Add(1,{ settings,capacity => BasicLoopbackSerialEndpoint{capacity} })
        ENDIF
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{clockSource,NULL,256,endpoints,NULL,deviceInput}}
        RETURN BasicSession{BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD KeyTrapsPrecedeMacrosAndReturnToTheInterruptedStatement() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{})
        Submit(session,e"10 IF O$<>\"FU\" OR INKEY$<>\"Z\" THEN ERROR 5")
        Submit(session,"20 END")
        Submit(session,e"100 O$=O$+\"F\":RETURN")
        Submit(session,e"200 O$=O$+\"U\":RETURN")
        Submit(session,e"KEY 1,\"MACRO\":ON KEY(1) GOSUB 100:KEY(1) ON")
        Submit(session,"KEY 15,CHR$(4)+CHR$(30):ON KEY(15) GOSUB 200:KEY(15) ON")
        keyboard:Post(BasicKeyStroke{1,30,4,0,4,FALSE,FALSE})
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        keyboard:PostCharacter(90)
        Submit(session,"GOTO 10")
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        Submit(session,e"IF INKEY$<>\"M\" THEN ERROR 5")
        Submit(session,"KEY(0) OFF")
        Assert.False(session:SubmitLine("ON KEY(1) GOSUB 999",CancellationToken.None))
        Submit(session,"IF ERR<>8 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD StoppedTimerCoalescesElapsedPeriodsAndRearmsOnReturn() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{})
        Submit(session,"10 IF N%<>0 THEN ERROR 5")
        Submit(session,"20 TIMER ON")
        Submit(session,"30 IF N%<>1 THEN ERROR 5")
        Submit(session,"40 STOP")
        Submit(session,"50 IF N%<>2 THEN ERROR 5")
        Submit(session,"60 TIMER OFF:END")
        Submit(session,"100 N%=N%+1:RETURN")
        Submit(session,"ON TIMER(1) GOSUB 100:TIMER ON:TIMER STOP")
        clockSource:Advance(5500)
        Submit(session,"GOTO 10")
        clockSource:Advance(500)
        Submit(session,"CONT")
        Submit(session,"IF N%<>2 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD EventFramesNestInsideOrdinarySubroutinesAndSurviveRenumbering() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{})
        Submit(session,"10 GOSUB 200:IF N%<>1 OR X%<>7 THEN ERROR 5")
        Submit(session,"20 TIMER OFF:END")
        Submit(session,"100 N%=N%+1:GOSUB 300:RETURN")
        Submit(session,"200 STOP:X%=7:RETURN")
        Submit(session,"300 Y%=3:RETURN")
        Submit(session,"ON TIMER(1) GOSUB 100:TIMER ON")
        Submit(session,"GOTO 10")
        clockSource:Advance(1000)
        Submit(session,"RENUM 1000")
        Submit(session,"CONT")
        Submit(session,"IF N%<>1 OR X%<>7 OR Y%<>3 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD PendingEventsWaitUntilTheErrorHandlerResumesAndRespectExplicitOff() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{})
        Submit(session,"10 ON ERROR GOTO 500")
        Submit(session,"20 ERROR 5")
        Submit(session,"30 IF N%<>1 THEN ERROR 5")
        Submit(session,"40 STOP:IF N%<>1 THEN ERROR 5")
        Submit(session,"50 END")
        Submit(session,"100 N%=N%+1:TIMER OFF:RETURN")
        Submit(session,"500 STOP")
        Submit(session,"510 IF N%<>0 THEN ERROR 5")
        Submit(session,"520 RESUME NEXT")
        Submit(session,"ON TIMER(1) GOSUB 100:TIMER ON")
        Submit(session,"GOTO 10")
        clockSource:Advance(1000)
        Submit(session,"CONT")
        clockSource:Advance(3000)
        Submit(session,"CONT")
        Submit(session,"IF N%<>1 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD PenSerialJoystickAndPlayEventsFollowTheSharedPriorityTable() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,deviceInput,TRUE)
        Submit(session,e"10 IF O$<>\"PCJM\" OR PEN(0)<>0 OR STRIG(0)<>0 THEN ERROR 5")
        Submit(session,"20 CLOSE:END")
        Submit(session,e"100 O$=O$+\"P\":PEN OFF:RETURN")
        Submit(session,e"200 O$=O$+INPUT$(1,1):RETURN")
        Submit(session,e"300 O$=O$+\"J\":RETURN")
        Submit(session,e"400 O$=O$+\"M\":RETURN")
        Submit(session,e"ON PEN GOSUB 100:PEN ON:OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        Submit(session,"ON COM(1) GOSUB 200:COM(1) ON:ON STRIG(0) GOSUB 300:STRIG(0) ON")
        Submit(session,e"ON PLAY(1) GOSUB 400:PLAY ON:PLAY \"MBMLT120O2L4CD\"")
        Submit(session,e"PRINT #1,\"C\";")
        deviceInput:PostPen(20,30,3,4,TRUE)
        deviceInput:PostJoystick(0,128,128,TRUE,FALSE)
        clockSource:Advance(500)
        Submit(session,"GOTO 10")
        Submit(session,e"IF O$<>\"PCJM\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ReturnLineRemovesTheEventFrameAndZeroTargetDisablesTheTrap() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{})
        Submit(session,"10 ERROR 5")
        Submit(session,"20 IF N%<>1 THEN ERROR 5")
        Submit(session,"30 END")
        Submit(session,"100 N%=N%+1:ON KEY(1) GOSUB 0:RETURN 20")
        Submit(session,"ON KEY(1) GOSUB 100:KEY(1) ON")
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        Submit(session,"GOTO 10")
        Submit(session,"IF N%<>1 THEN ERROR 5")
    END METHOD
END CLASS
