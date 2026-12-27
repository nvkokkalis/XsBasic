USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS TestProgramDevice IMPLEMENTS IBasicCharacterDevice, IBasicSerialEndpoint
    PRIVATE INITONLY _input AS BYTE[]
    PRIVATE INITONLY _failOnExtraRead AS LOGIC
    PRIVATE _position AS INT
    PUBLIC PROPERTY ReadCount AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY Closed AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY Written AS List<BYTE> AUTO GET := List<BYTE>{}
    PUBLIC PROPERTY AvailableBytes AS INT => _input:Length-_position
    PUBLIC PROPERTY ModemStatus AS BYTE => 0xB0

    PUBLIC CONSTRUCTOR(input AS BYTE[], failOnExtraRead := FALSE AS LOGIC)
        _input := input
        _failOnExtraRead := failOnExtraRead
    END CONSTRUCTOR

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        cancellation.ThrowIfCancellationRequested()
        ReadCount++
        IF _position == _input:Length
            IF _failOnExtraRead
                THROW BasicRuntimeException{57}
            ENDIF
            RETURN -1
        ENDIF
        VAR value := _input[_position]
        _position++
        RETURN value
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        Written:Add(character)
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Closed := TRUE
    END METHOD
END CLASS

PUBLIC CLASS ProgramDeviceTransferTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    PRIVATE STATIC METHOD PrepareImage(session AS BasicSession) AS VOID
        Submit(session,"DEF SEG=&H8000:POKE 100,13:POKE 101,26:POKE 102,10:POKE 103,255:POKE 104,65:POKE 105,66")
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryProgramSavesLeavePrinterBytesUnformatted() AS VOID
        VAR printers := BasicPrinters{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},printers}
        // GIO86 BSAVE/BINSAV set F_CODE before GIOLPT LPTSOT. The raw
        // printer branch leaves its column unchanged at the ready prompt.
        PrepareImage(session)
        Submit(session,e"WIDTH LPRINT 4:BSAVE \"LPT1:\",100,6")
        Assert.Equal(<BYTE>{0xFD,0,0x80,100,0,6,0,13,26,10,255,65,66},printers:GetPort(1):GetBytes())
        Submit(session,e"26 PRINT \"OK\"")
        Submit(session,e"WIDTH \"LPT2:\",4:SAVE \"LPT2:\"")
        Submit(session,e"WIDTH \"LPT3:\",4:SAVE \"LPT3:\",P")
        // Independent FF record with line 26, and its PENCOD transform,
        // excluding the disk-only plain EOF byte.
        Assert.Equal(Convert.FromHexString("FF79121A009120224F4B22000000"),printers:GetPort(2):GetBytes())
        Assert.Equal(Convert.FromHexString("FEE6A94F54E212BD623E1799228269"),printers:GetPort(3):GetBytes())
        Assert.Equal(0,printers:GetPort(1):Column)
        Assert.Equal(0,printers:GetPort(2):Column)
        Assert.Equal(0,printers:GetPort(3):Column)
    END METHOD

    [Theory];
    [InlineData("FF79121A009120224F4B22000000")];
    [InlineData("FE1AA94F54E212BD623E1799228269")];
    PUBLIC METHOD BinaryProgramsReadThroughEmbeddedControlZOnFiniteDevices(hex AS STRING) AS VOID
        // The FF fixture contains line 26. The FE fixture has an encrypted
        // link byte of 1A and an encrypted EOF without a plain DOS trailer.
        VAR device := TestProgramDevice{Convert.FromHexString(hex)}
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("PROGRAM",{ => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,registered}}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
        Submit(session,e"LOAD \"PROGRAM:\"")
        Assert.True(device:Closed)
        Submit(session,"RUN")
        Assert.Equal("OK"+Environment.NewLine,output:ToString())
        VAR serialDevice := TestProgramDevice{Convert.FromHexString(hex)}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity => serialDevice })
        VAR serialOptions := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR serialOutput := StringWriter{}
        USING VAR serialSession := BasicSession{BasicTextTerminal{TextReader.Null,serialOutput},BasicPrinters{},FALSE,serialOptions}
        Submit(serialSession,e"LOAD \"COM1:9600,N,8,1,ASC\",R")
        Assert.True(serialDevice:Closed)
        Assert.Equal("OK"+Environment.NewLine,serialOutput:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD MemoryImageDeviceReadStopsAtDeclaredLength() AS VOID
        VAR image := <BYTE>{0xFD,0,0x80,100,0,3,0,65,26,66}
        VAR device := TestProgramDevice{image,TRUE}
        VAR emptyDevice := TestProgramDevice{<BYTE>{0xFD,0,0x80,100,0,0,0},TRUE}
        VAR invalidDevice := TestProgramDevice{<BYTE>{0xFF},TRUE}
        VAR devices := Queue<TestProgramDevice>{}
        devices:Enqueue(device)
        devices:Enqueue(emptyDevice)
        devices:Enqueue(invalidDevice)
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("IMAGE",{ => devices:Dequeue() })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,registered}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,e"DEF SEG=&H8000:BLOAD \"IMAGE:\",100")
        Submit(session,"IF PEEK(100)<>65 OR PEEK(101)<>26 OR PEEK(102)<>66 THEN ERROR 5")
        Assert.Equal(image:Length,device:ReadCount)
        Assert.True(device:Closed)
        // A zero-byte image needs only its header.
        Submit(session,e"BLOAD \"IMAGE:\",100:IF PEEK(100)<>65 THEN ERROR 5")
        Assert.Equal(7,emptyDevice:ReadCount)
        Assert.True(emptyDevice:Closed)
        Assert.False(session:SubmitLine(e"BLOAD \"IMAGE:\",100",CancellationToken.None))
        Submit(session,"IF ERR<>54 OR PEEK(100)<>65 OR PEEK(101)<>26 THEN ERROR 5")
        Assert.Equal(1,invalidDevice:ReadCount)
        Assert.True(invalidDevice:Closed)
    END METHOD

    [Fact];
    PUBLIC METHOD LiveSerialMemoryImageNeedsNoTransportEof() AS VOID
        VAR image := <BYTE>{0xFD,0,0x80,100,0,3,0,65,26,66}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity =>
            VAR endpoint := BasicLoopbackSerialEndpoint{capacity}
            endpoint:Inject(image)
            RETURN endpoint
        })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(2)}
        Assert.True(session:SubmitLine(e"DEF SEG=&H8000:BLOAD \"COM1:9600,N,8,1,ASC\",100",cancellation:Token))
        Submit(session,"IF PEEK(100)<>65 OR PEEK(101)<>26 OR PEEK(102)<>66 THEN ERROR 5")
        // A complete transfer releases the communications file for reuse.
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:CLOSE 1")
    END METHOD

    [Theory];
    [InlineData("BIN,LF","FD0080640006000D1A0AFF4142")];
    [InlineData("ASC,LF","FD0080640006000D0A1A0AFF4142")];
    PUBLIC METHOD SerialBinarySaveUsesTheExplicitBinOutputOption(settings AS STRING, expected AS STRING) AS VOID
        VAR device := TestProgramDevice{<BYTE>{}}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ parameters,capacity => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        PrepareImage(session)
        // COMSOT checks the explicit BIN option for formatting, while
        // COMCLS checks the file's binary encoding for its EOF marker.
        Submit(session,e"BSAVE \"COM1:9600,N,8,1,"+settings+e"\",100,6")
        Assert.Equal(Convert.FromHexString(expected),device:Written:ToArray())
        Assert.True(device:Closed)
    END METHOD

    [Fact];
    PUBLIC METHOD BinaryDeviceInputIsBoundedByTheProgramWorkspace() AS VOID
        VAR bytes := BYTE[]{8192}
        bytes[0] := 0xFF
        VAR device := TestProgramDevice{bytes}
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("PROGRAM",{ => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,registered},8000}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Assert.False(session:SubmitLine(e"LOAD \"PROGRAM:\"",CancellationToken.None))
        Submit(session,"IF ERR<>7 THEN ERROR 5")
        Assert.True(device:ReadCount < bytes:Length)
        Assert.True(device:Closed)
    END METHOD

    [Fact];
    PUBLIC METHOD CancelledContinuousBinaryProgramInputReleasesSlotZero() AS VOID
        VAR bytes := Convert.FromHexString("FF79121A009120224F4B22000000")
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity =>
            VAR endpoint := BasicLoopbackSerialEndpoint{capacity}
            endpoint:Inject(bytes)
            RETURN endpoint
        })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,"10 A%=7:END")
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(100)}
        Assert.False(session:SubmitLine(e"LOAD \"COM1:9600,N,8,1,BIN\"",cancellation:Token))
        Assert.True(cancellation:IsCancellationRequested)
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:CLOSE 1")
        Submit(session,"RUN")
        Submit(session,"IF A%<>7 THEN ERROR 5")
    END METHOD
    [Theory];
    [InlineData("MERGE",0xFF)];
    [InlineData("MERGE",0xFE)];
    [InlineData("CHAIN MERGE",0xFF)];
    [InlineData("CHAIN MERGE",0xFE)];
    PUBLIC METHOD MergeRejectsTheBinaryMarkerWithoutReadingTheBody(command AS STRING, marker AS INT) AS VOID
        // DSKCOM OKGET2 tests FF/FE before entering the ASCII loader.
        VAR device := TestProgramDevice{<BYTE>{(BYTE)marker},TRUE}
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("PROGRAM",{ => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,registered}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,"10 A%=7:END")
        Assert.False(session:SubmitLine(command+e" \"PROGRAM:\"",CancellationToken.None))
        Submit(session,"IF ERR<>54 THEN ERROR 5")
        Assert.Equal(1,device:ReadCount)
        Assert.True(device:Closed)
        Submit(session,"RUN")
        Submit(session,"IF A%<>7 THEN ERROR 5")
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ settings,capacity =>
            VAR endpoint := BasicLoopbackSerialEndpoint{capacity}
            endpoint:Inject(<BYTE>{(BYTE)marker})
            RETURN endpoint
        })
        VAR serialOptions := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR serialSession := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,serialOptions}
        Submit(serialSession,"10 A%=7:END")
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(2)}
        Assert.False(serialSession:SubmitLine(command+e" \"COM1:9600,N,8,1,BIN\"",cancellation:Token))
        Assert.False(cancellation:IsCancellationRequested)
        Submit(serialSession,"IF ERR<>54 THEN ERROR 5")
        Submit(serialSession,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:CLOSE 1")
        Submit(serialSession,"RUN")
        Submit(serialSession,"IF A%<>7 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD AsciiDeviceProgramsKeepTheirLogicalEofAndStopAtIt() AS VOID
        VAR content := BasicText.Encode(e"10 PRINT 1+\n2\r\n20 END\r\n"+((CHAR)26):ToString()+"UNREAD")
        VAR device := TestProgramDevice{content,TRUE}
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("PROGRAM",{ => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,registered}}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
        Submit(session,e"LOAD \"PROGRAM:\",R")
        Assert.Equal(" 3 "+Environment.NewLine,output:ToString())
        Assert.Equal(content:Length-6,device:ReadCount)
        Assert.True(device:Closed)
    END METHOD

    [Theory];
    [InlineData("BIN")];
    [InlineData("ASC")];
    PUBLIC METHOD AsciiProgramLoadingOverridesTheSerialFileCode(settings AS STRING) AS VOID
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ parameters,capacity =>
            VAR endpoint := BasicLoopbackSerialEndpoint{capacity}
            endpoint:Inject(BasicText.Encode(e"10 PRINT 1+\n2\r\n"+((CHAR)26):ToString()))
            RETURN endpoint
        })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromSeconds(2)}
        Assert.True(session:SubmitLine(e"RUN \"COM1:9600,N,8,1,"+settings+e"\"",cancellation:Token))
        Assert.False(cancellation:IsCancellationRequested)
        Assert.Equal(" 3 "+Environment.NewLine,output:ToString())
        Submit(session,e"OPEN \"COM1:9600,N,8,1,BIN\" AS 1:CLOSE 1")
    END METHOD

    [Theory];
    [InlineData("BIN,LF","3130205052494E5420370D0A1A")];
    [InlineData("ASC,LF","3130205052494E5420370D0A1A")];
    [InlineData("BIN","3130205052494E5420370D1A")];
    PUBLIC METHOD AsciiSaveForcesAsciiEncodingAndDeviceEof(settings AS STRING, expected AS STRING) AS VOID
        // DSKCOM SAVE ,A calls SCDASC even when OPEN selected BIN.
        VAR device := TestProgramDevice{<BYTE>{}}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        endpoints:Add(1,{ parameters,capacity => device })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        Submit(session,"10 PRINT 7")
        Submit(session,e"SAVE \"COM1:9600,N,8,1,"+settings+e"\",A")
        Assert.Equal(Convert.FromHexString(expected),device:Written:ToArray())
        Assert.True(device:Closed)
    END METHOD

    [Theory];
    [InlineData("BIN,LF","3130205052494E5420312B0A0D0A320D0A1A")];
    [InlineData("BIN","3130205052494E5420312B0A0D320D1A")];
    PUBLIC METHOD SerialAsciiSaveRoundTripsContinuedLines(settings AS STRING, expected AS STRING) AS VOID
        VAR outputDevice := TestProgramDevice{<BYTE>{}}
        VAR inputDevice := TestProgramDevice{Convert.FromHexString(expected),TRUE}
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        VAR devices := Queue<TestProgramDevice>{}
        devices:Enqueue(outputDevice)
        devices:Enqueue(inputDevice)
        endpoints:Add(1,{ parameters,capacity => devices:Dequeue() })
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{NULL,NULL,32,endpoints}}
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
        Submit(session,e"10 PRINT 1+\n2")
        Submit(session,e"SAVE \"COM1:9600,N,8,1,"+settings+e"\",A")
        Assert.Equal(Convert.FromHexString(expected),outputDevice:Written:ToArray())
        Assert.True(outputDevice:Closed)
        Submit(session,e"RUN \"COM1:9600,N,8,1,BIN\"")
        Assert.True(inputDevice:Closed)
        Assert.Equal(" 3 "+Environment.NewLine,output:ToString())
    END METHOD
END CLASS
