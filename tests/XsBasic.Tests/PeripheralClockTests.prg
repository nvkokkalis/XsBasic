USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS PeripheralTestClock INHERIT TimeProvider
    PRIVATE _utc := DateTimeOffset{2024,2,28,12,34,56,TimeSpan.Zero} AS DateTimeOffset
    PRIVATE _timestamp AS INT64

    PUBLIC OVERRIDE PROPERTY TimestampFrequency AS INT64 => TimeSpan.TicksPerSecond
    PUBLIC OVERRIDE PROPERTY LocalTimeZone AS TimeZoneInfo => TimeZoneInfo.Utc

    PUBLIC OVERRIDE METHOD GetUtcNow() AS DateTimeOffset
        RETURN _utc
    END METHOD

    PUBLIC OVERRIDE METHOD GetTimestamp() AS INT64
        RETURN _timestamp
    END METHOD

    INTERNAL METHOD Advance(milliseconds AS INT) AS VOID
        _timestamp += (INT64)milliseconds*TimeSpan.TicksPerMillisecond
        _utc := _utc.AddMilliseconds(milliseconds)
    END METHOD
END CLASS

PUBLIC CLASS PeripheralClockTests
    PRIVATE STATIC METHOD SessionWith(clockSource AS TimeProvider) AS BasicSession
        VAR options := BasicSessionOptions{3,128,NULL,' ',NULL,BasicPeripheralOptions{clockSource}}
        RETURN BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options}
    END METHOD

    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Fact];
    PUBLIC METHOD GuestDateAndTimeCanBeSetAndAdvanceAcrossMidnight() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR session := SessionWith(clockSource)
        USING VAR another := SessionWith(clockSource)
        Submit(session,e"IF DATE$<>\"02-28-2024\" OR TIME$<>\"12:34:56\" THEN ERROR 5")
        Submit(session,e"DATE$=\"2/29/24\":TIME$=\"23:59:59.95\"")
        Submit(session,e"IF DATE$<>\"02-29-2024\" OR TIME$<>\"23:59:59\" OR MKS$(TIMER)<>MKS$(86399.95!) THEN ERROR 5")
        clockSource:Advance(50)
        Submit(session,e"IF DATE$<>\"03-01-2024\" OR TIME$<>\"00:00:00\" OR TIMER<>0 THEN ERROR 5")
        Submit(another,e"IF DATE$<>\"02-28-2024\" OR TIME$<>\"12:34:56\" THEN ERROR 5")
        Submit(session,e"DATE$=\"12-31-99\":TIME$=\"5:6\"")
        Submit(session,e"IF DATE$<>\"12-31-1999\" OR TIME$<>\"05:06:00\" THEN ERROR 5")
        Submit(session,"CLEAR")
        Submit(session,e"IF DATE$<>\"12-31-1999\" OR TIME$<>\"05:06:00\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD ClockValidationPreservesTheCurrentValueAndTimerUsesMbfTicks() AS VOID
        VAR clockSource := PeripheralTestClock{}
        USING VAR session := SessionWith(clockSource)
        Submit(session,e"TIME$=\"0\":IF TIMER<>0 THEN ERROR 5")
        clockSource:Advance(49)
        Submit(session,"IF TIMER<>0 THEN ERROR 5")
        clockSource:Advance(1)
        Submit(session,"IF MKS$(TIMER)<>MKS$(.05!) THEN ERROR 5")
        Submit(session,"RANDOMIZE TIMER")
        FOREACH source AS STRING IN <STRING>{e"DATE$=\"2-30-2024\"",e"DATE$=\"1/1/78\"",e"TIME$=\"24:00\"",e"TIME$=\"1:60\"",e"TIME$=\":30\""}
            Assert.False(session:SubmitLine(source,CancellationToken.None))
            Submit(session,"IF ERR<>5 THEN ERROR 5")
        NEXT
        Assert.False(session:SubmitLine("DATE$=1",CancellationToken.None))
        Submit(session,"IF ERR<>13 THEN ERROR 5")
        Submit(session,e"IF DATE$<>\"02-28-2024\" OR MKS$(TIMER)<>MKS$(.05!) THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD DateAndTimeAssignmentsCompleteBeforeTerminatorValidation() AS VOID
        // GWSTS DATES/TIMES parse the value, then call SETDAT/SETTIM.
        USING VAR session := SessionWith(PeripheralTestClock{})
        VAR cancel := CancellationToken.None
        Assert.False(session:SubmitLine(e"DATE$=\"03-04-2001\" 123",cancel))
        Submit(session,e"IF DATE$<>\"03-04-2001\" OR ERR<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"TIME$=\"02:03:04\" 123",cancel))
        Submit(session,e"IF TIME$<>\"02:03:04\" OR ERR<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine(e"DATE$=\"2-30-2024\" 123",cancel))
        Submit(session,e"IF ERR<>5 OR DATE$<>\"03-04-2001\" THEN ERROR 5")
        Assert.False(session:SubmitLine(e"TIME$=\"24:00\" 123",cancel))
        Submit(session,e"IF ERR<>5 OR TIME$<>\"02:03:04\" THEN ERROR 5")
    END METHOD
END CLASS
