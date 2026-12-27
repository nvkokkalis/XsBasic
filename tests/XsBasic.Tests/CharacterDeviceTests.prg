USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS TestControlDevice IMPLEMENTS IBasicCharacterDevice, IBasicDeviceControl
    PUBLIC PROPERTY LastCommand AS BYTE[] AUTO GET PRIVATE SET := <BYTE>{}
    PUBLIC PROPERTY Closed AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY Written AS List<BYTE> AUTO GET := List<BYTE>{}

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        cancellation.ThrowIfCancellationRequested()
        RETURN -1
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        Written:Add(character)
    END METHOD

    PUBLIC METHOD SendControl(command AS BYTE[], cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        LastCommand := command
    END METHOD

    PUBLIC METHOD ReceiveControl(cancellation AS CancellationToken) AS BYTE[]
        cancellation.ThrowIfCancellationRequested()
        RETURN <BYTE>{79,75,130}
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Closed := TRUE
    END METHOD
END CLASS

PUBLIC CLASS CharacterDeviceTests
    [Fact];
    PUBLIC METHOD IoctlUsesTheOpenedDeviceAndItsExactCp437ControlBytes() AS VOID
        VAR device := TestControlDevice{}
        VAR registered := Dictionary<STRING,Func<IBasicCharacterDevice>>{}
        registered:Add("CONTROL",{ => device })
        VAR peripheralOptions := BasicPeripheralOptions{NULL,registered}
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,peripheralOptions}
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"OPEN \"\\DEV\\CONTROL\" FOR OUTPUT AS #1",cancel))
        Assert.True(session:SubmitLine(e"IOCTL #1,\"MODE\"+CHR$(130):IF IOCTL$(#1)<>\"OK\"+CHR$(130) THEN ERROR 5",cancel))
        Assert.Equal(<BYTE>{77,79,68,69,130},device:LastCommand)
        Assert.True(session:SubmitLine(e"IOCTL 1,\"MODE\"+CHR$(130):IF IOCTL $(1)<>\"OK\"+CHR$(130) THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"PRINT #1,\"OUT\";:CLOSE 1",cancel))
        Assert.Equal(<BYTE>{79,85,84},device:Written:ToArray())
        Assert.True(device:Closed)
        Assert.False(session:SubmitLine(e"IOCTL 1,\"TEST\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>52 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"OPEN \"LPT1:\" FOR OUTPUT AS 1",cancel))
        Assert.False(session:SubmitLine(e"IOCTL 1,\"TEST\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("PRINT IOCTL$(1)",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD MotorValidatesTheCompatibilityCommand() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("MOTOR:MOTOR 0:MOTOR 255",cancel))
        Assert.False(session:SubmitLine("MOTOR -1",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"MOTOR \"ON\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>13 THEN ERROR 5",cancel))
    END METHOD
END CLASS
