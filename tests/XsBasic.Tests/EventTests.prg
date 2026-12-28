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

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD GuestBiosKeysPassTrapsOnceBeforeMacroExpansion(redirected AS LOGIC) AS VOID
        // GIOKYB POLKEY/KEYTRP checks function keys before queueing
        // their macro input. Publish words through the BIOS tail pointer,
        // including a trapped word between ordinary keys across ring wrap.
        USING VAR keyboard := BasicKeyboardQueue{}
        VAR terminal := IIF(redirected,BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega,NULL,TRUE,NULL,TRUE,TRUE},;
            BasicTextTerminal{keyboard,TextWriter.Null,BasicDisplayPublisher{}})
        USING VAR session := BasicSession{terminal}
        Submit(session,e"10 KEY 1,\"MACRO\":ON KEY(1) GOSUB 100:KEY(1) ON")
        Submit(session,e"20 OPEN \"KYBD:\" FOR INPUT AS 1:DEF SEG=0:POKE &H41A,58:POKE &H41C,58")
        Submit(session,"30 C%=65:S%=30:GOSUB 200:C%=0:S%=59:GOSUB 200:C%=90:S%=44:GOSUB 200")
        Submit(session,e"40 IF N%<>1 OR INPUT$(2,1)<>\"AZ\" THEN ERROR 5")
        Submit(session,"50 IF PEEK(&H41A)<>PEEK(&H41C) THEN ERROR 5")
        Submit(session,"60 KEY(1) STOP:C%=0:S%=59:GOSUB 200:GOSUB 200:IF N%<>1 THEN ERROR 5")
        Submit(session,"70 KEY(1) ON:IF N%<>2 THEN ERROR 5")
        Submit(session,e"80 KEY(1) OFF:GOSUB 200:IF INPUT$(1,1)<>\"M\" OR N%<>2 THEN ERROR 5")
        Submit(session,"90 CLOSE:END")
        Submit(session,"100 N%=N%+1:RETURN")
        Submit(session,"200 P%=PEEK(&H41C):POKE &H400+P%,C%:POKE &H401+P%,S%:POKE &H41C,30+(P%-28) MOD 32:RETURN")
        Submit(session,"RUN")
    END METHOD

    [Fact];
    PUBLIC METHOD BloadCompletesTheGuestKeyboardBlockBeforeTrappingKeys() AS VOID
        VAR ordinaryImage := Path.Combine(Path.GetTempPath(),"xsbasic-key-"+Guid.NewGuid():ToString("N")+".bas")
        VAR functionImage := Path.Combine(Path.GetTempPath(),"xsbasic-key-"+Guid.NewGuid():ToString("N")+".bas")
        TRY
            // Both FD images replace the BIOS head, tail and first word.
            // The first must replace the stale F1 bytes with an ordinary Z
            // before event polling, while the second publishes a real F1.
            File.WriteAllBytes(ordinaryImage,<BYTE>{0xFD,0,0,0x1A,4,6,0,30,0,32,0,90,44,26})
            File.WriteAllBytes(functionImage,<BYTE>{0xFD,0,0,0x1A,4,6,0,30,0,32,0,0,59,26})
            USING VAR keyboard := BasicKeyboardQueue{}
            USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{})
            Submit(session,e"10 KEY 1,\"\":DEF SEG=0:POKE &H41E,0:POKE &H41F,59:POKE &H41C,32")
            Submit(session,"20 IF INKEY$<>CHR$(0)+CHR$(59) THEN ERROR 5")
            Submit(session,e"30 KEY 1,\"MACRO\":ON KEY(1) GOSUB 100:KEY(1) ON")
            Submit(session,e"40 BLOAD \""+ordinaryImage+e"\"")
            Submit(session,e"50 IF N%<>0 OR INKEY$<>\"Z\" THEN ERROR 5")
            Submit(session,e"60 BLOAD \""+functionImage+e"\"")
            Submit(session,e"70 IF N%<>1 OR INKEY$<>\"\" THEN ERROR 5")
            Submit(session,"80 END")
            Submit(session,"100 N%=N%+1:RETURN")
            Submit(session,"RUN")
        FINALLY
            File.Delete(ordinaryImage)
            File.Delete(functionImage)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD SuspendedPeripheralReadsConsumeOnlyTheirOwnRequests() AS VOID
        VAR input := BasicPeripheralInput{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,input)
        // GWSTS PENF/STRIGF call TSTCEV, which returns and clears T_REQ.
        // The instantaneous queries leave the pending edges intact.
        Submit(session,"10 IF PEN(3)<>-1 OR STRIG(1)<>-1 OR STRIG(7)<>-1 THEN ERROR 5")
        Submit(session,"20 IF PEN(0)<>-1 OR PEN(0)<>0 THEN ERROR 5")
        Submit(session,"30 IF STRIG(0)<>-1 OR STRIG(0)<>0 THEN ERROR 5")
        Submit(session,"40 PEN ON:STRIG(0) ON:STRIG(6) ON")
        Submit(session,"50 IF P%<>0 OR J%<>0 OR K%<>1 THEN ERROR 5")
        Submit(session,"60 STOP")
        Submit(session,"70 IF P%<>1 OR J%<>1 OR K%<>1 THEN ERROR 5")
        Submit(session,"80 END")
        Submit(session,"100 P%=P%+1:RETURN")
        Submit(session,"200 J%=J%+1:RETURN")
        Submit(session,"300 K%=K%+1:RETURN")
        Submit(session,"ON PEN GOSUB 100:PEN ON:PEN STOP:ON STRIG(0) GOSUB 200:STRIG(0) ON:STRIG(0) STOP")
        Submit(session,"ON STRIG(6) GOSUB 300:STRIG(6) ON:STRIG(6) STOP")
        input:PostPen(12,13,2,2,TRUE)
        input:PostJoystick(0,128,128,TRUE,FALSE)
        input:PostJoystick(1,128,128,FALSE,TRUE)
        Submit(session,"GOTO 10")
        input:ReleasePen()
        input:PostPen(14,15,2,2,TRUE)
        input:PostJoystick(0,128,128,FALSE,FALSE)
        input:PostJoystick(0,128,128,TRUE,FALSE)
        Submit(session,"CONT")
        Submit(session,"IF P%<>1 OR J%<>1 OR K%<>1 THEN ERROR 5")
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

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD SimultaneousKeyTimerAndPlayRequestsDispatchInOrderAndRearm(errorHandler AS LOGIC) AS VOID
        // The later ON ERROR reference specifies KEY, TIMER, PLAY after
        // RESUME. The same priority table handles ordinary checkpoints.
        VAR clockSource := PeripheralTestClock{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,BasicPeripheralInput{})
        IF errorHandler
            Submit(session,"10 ON ERROR GOTO 500")
            Submit(session,"20 ERROR 5")
            Submit(session,"500 STOP")
            Submit(session,e"510 IF O$<>\"\" THEN ERROR 5")
            Submit(session,"520 RESUME NEXT")
        ELSE
            Submit(session,"20 STOP")
        ENDIF
        Submit(session,e"30 ON ERROR GOTO 0:IF O$<>\"KTM\" THEN ERROR 5")
        Submit(session,e"40 PLAY \"MBMLT120O2L4C P4\":STOP")
        Submit(session,e"50 IF O$<>\"KTMKTM\" THEN ERROR 5")
        Submit(session,"60 KEY(1) OFF:TIMER OFF:PLAY OFF:END")
        Submit(session,e"100 O$=O$+\"K\":RETURN")
        Submit(session,e"200 O$=O$+\"T\":RETURN")
        Submit(session,e"300 O$=O$+\"M\":RETURN")
        Submit(session,"ON KEY(1) GOSUB 100:KEY(1) ON")
        Submit(session,"ON TIMER(1) GOSUB 200:TIMER ON")
        Submit(session,e"ON PLAY(1) GOSUB 300:PLAY ON:PLAY \"MBMLT120O2L4C P4\"")
        Submit(session,IIF(errorHandler,"GOTO 10","GOTO 20"))
        clockSource:Advance(1000)
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        Submit(session,"CONT")
        clockSource:Advance(1000)
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        Submit(session,"CONT")
        Submit(session,e"IF O$<>\"KTMKTM\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD PenSerialJoystickAndPlayEventsFollowTheSharedPriorityTable() AS VOID
        VAR clockSource := PeripheralTestClock{}
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,deviceInput,TRUE)
        Submit(session,e"10 IF O$<>\"PKCJTM\" OR PEN(0)<>0 OR STRIG(0)<>0 THEN ERROR 5")
        Submit(session,"20 CLOSE:END")
        Submit(session,e"100 O$=O$+\"P\":PEN OFF:RETURN")
        Submit(session,e"200 O$=O$+INPUT$(1,1):RETURN")
        Submit(session,e"300 O$=O$+\"J\":RETURN")
        Submit(session,e"400 O$=O$+\"M\":RETURN")
        Submit(session,e"500 O$=O$+\"K\":RETURN")
        Submit(session,e"600 O$=O$+\"T\":RETURN")
        Submit(session,e"ON PEN GOSUB 100:PEN ON:OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        Submit(session,"ON COM(1) GOSUB 200:COM(1) ON:ON STRIG(0) GOSUB 300:STRIG(0) ON")
        Submit(session,"ON KEY(1) GOSUB 500:KEY(1) ON:ON TIMER(1) GOSUB 600:TIMER ON")
        Submit(session,e"ON PLAY(1) GOSUB 400:PLAY ON:PLAY \"MBMLT120O2L4C P4\"")
        Submit(session,e"PRINT #1,\"C\";")
        deviceInput:PostPen(20,30,3,4,TRUE)
        deviceInput:PostJoystick(0,128,128,TRUE,FALSE)
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        clockSource:Advance(1000)
        Submit(session,"GOTO 10")
        Submit(session,e"IF O$<>\"PKCJTM\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD CompletedEventRegistrationsSurviveTrailingSyntaxAndUndefinedTargets() AS VOID
        // GWMAIN ONGSB0/RSTRAP and GWSTS SETGSB install the target before
        // checking its terminator. All six registrations use the shared path.
        VAR clockSource := PeripheralTestClock{}
        VAR deviceInput := BasicPeripheralInput{}
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(clockSource,keyboard,deviceInput,TRUE)
        Submit(session,e"10 IF O$<>\"PKCJTM\" THEN ERROR 5")
        Submit(session,"20 CLOSE:END")
        Submit(session,e"30 IF O$<>\"PKCJTM\" OR INKEY$<>\"Z\" THEN ERROR 5")
        Submit(session,"40 END")
        Submit(session,e"100 O$=O$+\"P\":PEN OFF:RETURN")
        Submit(session,"200 O$=O$+INPUT$(1,1):RETURN")
        Submit(session,e"300 O$=O$+\"J\":RETURN")
        Submit(session,e"400 O$=O$+\"M\":RETURN")
        Submit(session,e"500 O$=O$+\"K\":RETURN")
        Submit(session,e"600 O$=O$+\"T\":RETURN")
        FOREACH source AS STRING IN <STRING>{"ON PEN GOSUB 100 PRINT","ON COM(1) GOSUB 200 PRINT",;
            "ON STRIG(0) GOSUB 300 PRINT","ON PLAY(1) GOSUB 400 PRINT",;
            "ON KEY(1) GOSUB 500 PRINT","ON TIMER(1) GOSUB 600 PRINT"}
            Assert.False(session:SubmitLine(source,CancellationToken.None),source)
        NEXT
        Assert.False(session:SubmitLine("ON KEY(1) GOSUB 999 PRINT",CancellationToken.None))
        Submit(session,"IF ERR<>8 THEN ERROR 5")
        Submit(session,e"PEN ON:OPEN \"COM1:9600,N,8,1,BIN\" AS 1:COM(1) ON:STRIG(0) ON")
        Submit(session,e"KEY(1) ON:TIMER ON:PLAY ON:PLAY \"MBMLT120O2L4C P4\"")
        Submit(session,e"PRINT #1,\"C\";")
        deviceInput:PostPen(20,30,3,4,TRUE)
        deviceInput:PostJoystick(0,128,128,TRUE,FALSE)
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        clockSource:Advance(1000)
        Submit(session,"GOTO 10")
        Assert.False(session:SubmitLine("ON KEY(1) GOSUB 0 PRINT",CancellationToken.None))
        Submit(session,e"KEY 1,\"Z\":STRIG(0) OFF:TIMER OFF:PLAY OFF:COM(1) OFF")
        keyboard:Post(BasicKeyStroke{0,59,0,59})
        Submit(session,"GOTO 30")
    END METHOD

    [Fact];
    PUBLIC METHOD CalculatedOnSelectorsRequireParenthesesForLeadingTimerFunction() AS VOID
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR session := SessionWith(PeripheralTestClock{},keyboard,BasicPeripheralInput{})
        Submit(session,"10 ON ERROR GOTO 900")
        Submit(session,"20 ON TIMER*0+1 GOSUB 100")
        Submit(session,"30 ON (TIMER*0+1) GOSUB 100")
        Submit(session,"40 ON 1+TIMER*0 GOSUB 100")
        Submit(session,"50 ON (PLAY(0)*0+1) GOSUB 100")
        Submit(session,"55 ON TIMER*0+1 GOTO 999")
        Submit(session,"56 ON (TIMER*0+1) GOTO 60")
        Submit(session,"57 ERROR 5")
        Submit(session,"60 ON ERROR GOTO 0:IF N%<>3 OR E%<>2 THEN ERROR 5")
        Submit(session,"70 END")
        Submit(session,"100 N%=N%+1:RETURN")
        Submit(session,"900 IF ERR=2 AND (ERL=20 OR ERL=55) THEN E%=E%+1:RESUME NEXT")
        Submit(session,"910 ERROR 5")
        Submit(session,"RUN")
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
