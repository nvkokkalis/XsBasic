USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SerialTests
    [Fact];
    PUBLIC METHOD ReceiveStatusKeepsFaultsAcrossPollsAndRearmsAfterDraining() AS VOID
        // The loopback and Windows ClearCommError paths share this latch.
        VAR faults := BasicSerialReceiveFaults{}
        faults:Observe(3,3)
        faults:Observe(3,3)
        Assert.Equal(69,Assert.Throws<BasicRuntimeException>({ => faults:CheckInput() }):Code)
        faults:Observe(3,3)
        faults:CheckInput()
        faults:Observe(2,3)
        faults:Observe(3,3)
        Assert.Equal(69,Assert.Throws<BasicRuntimeException>({ => faults:CheckInput() }):Code)
        faults:Observe(0,3,TRUE,TRUE)
        faults:Observe(0,3)
        Assert.Equal(69,Assert.Throws<BasicRuntimeException>({ => faults:CheckInput() }):Code)
        Assert.Equal(57,Assert.Throws<BasicRuntimeException>({ => faults:CheckInput() }):Code)
        faults:CheckInput()
    END METHOD

    [Theory];
    [InlineData(e"A$=INPUT$(2,1)",e"A$=\"A\"+CHR$(13)")];
    [InlineData("INPUT #1,A$",e"A$=\"A\"")];
    [InlineData("LINE INPUT #1,A$",e"A$=\"A\"")];
    [InlineData("GET #1,2",e"R$=\"A\"+CHR$(13)")];
    PUBLIC METHOD FillingTheReceiveQueueReportsOneInputErrorAndKeepsTheBytes(command AS STRING, assertion AS STRING) AS VOID
        // The later Microsoft communications guide and PC-BASIC INPUT
        // forms specify error 69 on the first input after a full queue.
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:2"})
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1 LEN=2:FIELD 1,2 AS R$")
        Submit(session,e"A$=\"KEEP\":LSET R$=\"ZZ\":PRINT #1,\"A\"+CHR$(13);")
        Submit(session,"IF LOC(1)<>2 OR LOF(1)<>0 OR EOF(1)<>0 OR (INP(&H3FD) AND 1)<>1 THEN ERROR 5")
        Assert.False(session:SubmitLine(command,CancellationToken.None))
        Submit(session,e"IF ERR<>69 OR EXTERR(0)<>111 OR LOC(1)<>2 OR A$<>\"KEEP\" OR R$<>\"ZZ\" THEN ERROR 5")
        Submit(session,command)
        Submit(session,"IF NOT ("+assertion+") OR LOC(1)<>0 OR LOF(1)<>2 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ExternalArrivalRetainsItsPrefixAndRawUartReadsDoNotClearTheFault() AS VOID
        VAR endpoint := BasicLoopbackSerialEndpoint{4}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity => endpoint })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,4,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        endpoint:Inject(BasicText.Encode("ABCDEF"))
        Submit(session,"IF LOC(1)<>4 OR LOF(1)<>0 OR INP(&H3F8)<>65 OR LOC(1)<>3 THEN ERROR 5")
        Assert.False(session:SubmitLine("A$=INPUT$(3,1)",CancellationToken.None))
        Submit(session,e"IF ERR<>69 OR LOC(1)<>3 THEN ERROR 5")
        Submit(session,e"IF INPUT$(3,1)<>\"BCD\" THEN ERROR 5")
        endpoint:Inject(BasicText.Encode("1234"))
        Assert.False(session:SubmitLine("A$=INPUT$(4,1)",CancellationToken.None))
        Submit(session,e"IF ERR<>69 OR INPUT$(4,1)<>\"1234\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ComEventAndStatusPollingLeaveTheReadFaultForTheErrorHandler() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:2"})
        Submit(session,e"10 OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        Submit(session,"20 ON COM(1) GOSUB 100:COM(1) ON:ON ERROR GOTO 200")
        Submit(session,e"30 PRINT #1,\"AB\";")
        Submit(session,"40 A$=INPUT$(2,1)")
        Submit(session,e"50 IF C%<>1 OR E%<>1 OR A$<>\"AB\" THEN ERROR 5")
        Submit(session,"60 CLOSE:END")
        Submit(session,"100 IF LOC(1)<>2 OR LOF(1)<>0 THEN ERROR 5")
        Submit(session,"110 C%=C%+1:COM(1) OFF:RETURN")
        Submit(session,"200 IF ERR<>69 OR ERL<>40 OR LOC(1)<>2 THEN ERROR 5")
        Submit(session,"210 E%=E%+1:RESUME")
        Submit(session,"RUN")
        Submit(session,"IF C%<>1 OR E%<>1 THEN ERROR 5")
    END METHOD

    [Theory];
    [InlineData("A$=INPUT$(1,1)",e"A$=\"A\"")];
    [InlineData("GET 1,1",e"LEFT$(R$,1)=\"A\"")];
    PUBLIC METHOD ReceiveFaultPrecedesConsumptionOfAnAsciiBackedUpByte(command AS STRING, assertion AS STRING) AS VOID
        VAR endpoint := BasicLoopbackSerialEndpoint{3}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity => endpoint })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,3,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"OPEN \"COM1:9600,N,8,1,ASC\" AS 1 LEN=2:FIELD 1,2 AS R$")
        endpoint:Inject(BasicText.Encode("A"))
        Submit(session,"IF EOF(1)<>0 OR LOC(1)<>1 OR LOF(1)<>3 THEN ERROR 5")
        endpoint:Inject(BasicText.Encode("BCD"))
        Assert.False(session:SubmitLine(command,CancellationToken.None))
        Submit(session,"IF ERR<>69 OR LOC(1)<>4 THEN ERROR 5")
        Submit(session,command)
        Submit(session,e"IF NOT ("+assertion+e") OR INPUT$(3,1)<>\"BCD\" THEN ERROR 5")
    END METHOD

    PRIVATE STATIC METHOD SessionWith(arguments AS STRING[]) AS BasicSession
        VAR options := BasicHostOptions{arguments}:SessionOptions
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD SerialParametersAndBufferOptionsFollowTheReferenceDefaults() AS VOID
        VAR defaults := BasicSerialSettings.Parse("")
        Assert.Equal(300,defaults:BaudRate)
        Assert.Equal('E',defaults:Parity)
        Assert.Equal(7,defaults:DataBits)
        Assert.Equal(1000,defaults:CtsTimeout)
        Assert.Equal(1.5, BasicSerialSettings.Parse("110,N,5"):StopBits)
        Assert.Equal(1.5, BasicSerialSettings.Parse("300,N,5,1.5"):StopBits)
        VAR parsed := BasicSerialSettings.Parse("9600,N,8,1,RS,CS25,DS,CD50,LF,PE,BIN")
        Assert.Equal(9600,parsed:BaudRate)
        Assert.Equal(25,parsed:CtsTimeout)
        Assert.Equal(0,parsed:DsrTimeout)
        Assert.Equal(50,parsed:CarrierTimeout)
        Assert.True(parsed:AppendLineFeed .AND. parsed:ParityCheck .AND. parsed:RawOutput .AND. parsed:SuppressRts)
        Assert.Throws<BasicRuntimeException>({ => BasicSerialSettings.Parse("1234,N,8") })
        Assert.Throws<BasicRuntimeException>({ => BasicSerialSettings.Parse("300,E,8") })
        Assert.Throws<BasicRuntimeException>({ => BasicSerialSettings.Parse("300,,,,BIN,ASC") })
        VAR options := BasicHostOptions{<STRING>{"/C:32","--com1","loopback","--com2","port:COM7"}}:SessionOptions
        Assert.Equal(32,options:Peripherals:SerialBufferSize)
        Assert.Equal(2,options:Peripherals:SerialEndpoints:Count)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--com1","port:missing"}} })
    END METHOD

    [Fact];
    PUBLIC METHOD SerialGetPutAndDirectIoShareTheReceiveBufferAndFieldStorage() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:16"})
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1 LEN=8:FIELD 1,8 AS R$")
        Submit(session,e"LSET R$=CHR$(0)+CHR$(26)+CHR$(130)+\"A\":PUT 1,4")
        Submit(session,"IF LOC(1)<>4 OR LOF(1)<>12 OR EOF(1)<>0 THEN ERROR 5")
        Submit(session,e"LSET R$=STRING$(8,0):GET 1,4:IF LEFT$(R$,4)<>CHR$(0)+CHR$(26)+CHR$(130)+\"A\" THEN ERROR 5")
        Submit(session,"IF LOC(1)<>0 OR LOF(1)<>16 OR EOF(1)<>-1 THEN ERROR 5")
        Submit(session,e"PRINT #1,CHR$(0)+CHR$(26)+CHR$(130);:IF INPUT$(3,1)<>CHR$(0)+CHR$(26)+CHR$(130) THEN ERROR 5")
        Assert.False(session:SubmitLine("GET 1,9",CancellationToken.None))
        Submit(session,"IF ERR<>5 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"OPEN \"AUX\" AS 2",CancellationToken.None))
        Submit(session,"IF ERR<>55 THEN ERROR 5:CLOSE 1")
        Submit(session,"CLOSE 1")
        Submit(session,e"OPEN \"AUX\" AS 1:CLOSE 1")
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiSerialRecordReadsKeepControlBytesAndConsumeBackedUpInput() AS VOID
        // GIOCOM COMRND GETLOP stores COMSIN's returned byte regardless of
        // the ASCII EOF carry flag. Sequential EOF remains independent.
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:32"})
        Submit(session,e"OPEN \"COM1:9600,N,8,1,ASC\" AS #1 LEN=6:FIELD #1,6 AS R$")
        Submit(session,e"LSET R$=\"A\"+CHR$(26)+CHR$(13)+CHR$(10)+\"BC\":PUT #1")
        Submit(session,"IF EOF(1)<>0 OR LOC(1)<>6 THEN ERROR 5")
        Submit(session,e"LSET R$=\"\":GET #1:IF R$<>\"A\"+CHR$(26)+CHR$(13)+CHR$(10)+\"BC\" OR LOC(1)<>0 THEN ERROR 5")
        Submit(session,e"PRINT #1,\"X\"+CHR$(26)+\"Y\";:IF INPUT$(1,#1)<>\"X\" OR EOF(1)<>-1 THEN ERROR 5")
        Submit(session,e"GET #1,1:IF LEFT$(R$,1)<>\"Y\" OR EOF(1)<>-1 THEN ERROR 5")
        Submit(session,"CLOSE")
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiSerialGetDoesNotDiscardTheDeferredLineFeed() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:16"})
        Submit(session,e"OPEN \"COM1:9600,N,8,1,ASC\" AS #1 LEN=2:FIELD #1,2 AS R$")
        Submit(session,e"PRINT #1,\"Q\"+CHR$(13);:LINE INPUT #1,S$:IF S$<>\"Q\" THEN ERROR 5")
        Submit(session,e"LSET R$=CHR$(10)+\"Z\":PUT #1:GET #1:IF R$<>CHR$(10)+\"Z\" THEN ERROR 5")
        Submit(session,e"LSET R$=CHR$(10)+\"W\":PUT #1:IF INPUT$(2,#1)<>CHR$(10)+\"W\" THEN ERROR 5")
        Submit(session,"CLOSE")
    END METHOD

    [Fact];
    PUBLIC METHOD FormattedSerialOutputAndLineInputUseThePortWidthAndLfOption() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:32"})
        Submit(session,e"WIDTH \"COM1:\",4:OPEN \"COM1:9600,N,8,1\" AS 1:PRINT #1,\"ABCDE\"")
        Submit(session,e"IF INPUT$(7,1)<>\"ABCD\"+CHR$(13)+\"E\"+CHR$(13) THEN ERROR 5")
        Submit(session,e"PRINT #1,\"AB\":LINE INPUT #1,S$:IF S$<>\"AB\" THEN ERROR 5")
        Submit(session,e"PRINT #1,\"C\":LINE INPUT #1,S$:IF S$<>\"C\" THEN ERROR 5")
        Submit(session,e"CLOSE:OPEN \"COM1:9600,N,8,1,LF\" AS 1:PRINT #1,\"A\"")
        Submit(session,e"IF INPUT$(3,1)<>\"A\"+CHR$(13)+CHR$(10) THEN ERROR 5")
        Submit(session,"CLOSE")
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidSerialInputDestinationsPreserveReceiveQueue() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:8"})
        USING VAR cancel := CancellationTokenSource{TimeSpan.FromSeconds(3)}
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:DIM A%(0),S$(0):PRINT #1,\"11,22\"+CHR$(13);")
        Assert.False(session:SubmitLine("INPUT #1,A%(1)",cancel:Token))
        Submit(session,"IF ERR<>9 OR LOC(1)<>6 THEN ERROR 5")
        Assert.True(session:SubmitLine("INPUT #1,B%:IF B%<>11 OR LOC(1)<>3 THEN ERROR 5",cancel:Token))
        Assert.False(session:SubmitLine("LINE INPUT #1,S$(1)",cancel:Token))
        Submit(session,"IF ERR<>9 OR LOC(1)<>3 THEN ERROR 5")
        Assert.True(session:SubmitLine(e"LINE INPUT #1,T$:IF T$<>\"22\" OR LOC(1)<>0 THEN ERROR 5",cancel:Token))
        Submit(session,"CLOSE")
    END METHOD

    [Fact];
    PUBLIC METHOD OverflowAndCancelledSerialReadsRetainTheFileAndQueuedData() AS VOID
        USING VAR session := SessionWith(<STRING>{"--com1","loopback","/C:2"})
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1")
        Assert.False(session:SubmitLine(e"PRINT #1,\"ABC\";",CancellationToken.None))
        Submit(session,"IF ERR<>69 OR EXTERR(0)<>111 THEN ERROR 5")
        Assert.False(session:SubmitLine("A$=INPUT$(2,1)",CancellationToken.None))
        Submit(session,"IF ERR<>69 OR LOC(1)<>2 THEN ERROR 5")
        Submit(session,e"IF INPUT$(2,1)<>\"AB\" THEN ERROR 5")
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(50)}
        Assert.False(session:SubmitLine("A$=INPUT$(1,1)",cancellation:Token))
        Submit(session,e"PRINT #1,\"Z\";:IF INPUT$(1,1)<>\"Z\" THEN ERROR 5")
        Submit(session,"RESET")
        USING VAR disabled := SessionWith(<STRING>{"--com1","loopback","/C:0"})
        Assert.False(disabled:SubmitLine(e"OPEN \"COM1:\" AS 1",CancellationToken.None))
        Submit(disabled,"IF ERR<>68 THEN ERROR 5")
    END METHOD
END CLASS
