USING System
USING System.Diagnostics
USING System.Globalization
USING System.IO
USING System.Threading
USING Xunit
USING Xunit.Abstractions
USING XsBasic.Core
NAMESPACE XsBasic.Tests

// A flat array isolates the processor from the BASIC and device dispatchers.
INTERNAL SEALED CLASS FlatCpuTestBus IMPLEMENTS IBasic8086Bus
    PRIVATE INITONLY _memory := BYTE[]{0x100000} AS BYTE[]

    PUBLIC METHOD ReadMemory(address AS INT) AS BYTE
        RETURN _memory[address]
    END METHOD

    PUBLIC METHOD WriteMemory(address AS INT, value AS BYTE) AS VOID
        _memory[address] := value
    END METHOD

    PUBLIC METHOD ReadMemoryWord(firstAddress AS INT, secondAddress AS INT) AS INT
        RETURN (INT)_memory[firstAddress] | ((INT)_memory[secondAddress] << 8)
    END METHOD

    PUBLIC METHOD WriteMemoryWord(firstAddress AS INT, secondAddress AS INT, value AS INT) AS VOID
        _memory[firstAddress] := (BYTE)(value & 255)
        _memory[secondAddress] := (BYTE)((value >> 8) & 255)
    END METHOD

    PUBLIC METHOD ReadPort(port AS INT) AS BYTE
        RETURN 255
    END METHOD

    PUBLIC METHOD WritePort(port AS INT, value AS BYTE) AS VOID
        NOP
    END METHOD
END CLASS

// The ordinary test suite stays independent of wall-clock performance.
// Measure-Cpu.ps1 runs these workloads in isolation in a Release test host.
[Collection("CPU verification")];
PUBLIC CLASS CpuPerformanceTests
    PRIVATE CONST CallsPerSample := 3 AS INT
    PRIVATE INITONLY _output AS ITestOutputHelper
    PRIVATE _samples AS INT
    PRIVATE _warmup AS INT
    PRIVATE _filter := String.Empty AS STRING

    PUBLIC CONSTRUCTOR(output AS ITestOutputHelper)
        _output := output
    END CONSTRUCTOR

    [Fact];
    PUBLIC METHOD MeasureReleaseWorkloads() AS VOID
        IF Environment.GetEnvironmentVariable("XSBASIC_CPU_BENCHMARK") != "1"
            RETURN
        ENDIF
        _samples := ReadCount("XSBASIC_CPU_BENCHMARK_SAMPLES",7,3)
        _warmup := ReadCount("XSBASIC_CPU_BENCHMARK_WARMUP",3,1)
        _filter := Environment.GetEnvironmentVariable("XSBASIC_CPU_BENCHMARK_FILTER") ?? String.Empty
        _output:WriteLine("CPU-RUNTIME|"+Environment.Version.ToString()+"|"+CallsPerSample.ToString(CultureInfo.InvariantCulture))

        MeasureProcessor()
        MeasureCall("call-register-branch","B85A5ABB200031C940E2FD4B75F82EA30002CB",4194405,;
            BasicVideoProfile.Cga,NULL,"IF PEEK(512)<>90 OR PEEK(513)<>90 THEN ERROR 5")
        // MOV AX,[BX]; INC AX; MOV [BX],AX, including an actual segment change.
        MeasureCall("call-word-memory","1EB800608ED8BB0002BA1000C7075AA531C98B07408907E2F94A75F41FCB",4194360,;
            BasicVideoProfile.Cga,NULL,"DEF SEG=&H6000:IF PEEK(512)<>90 OR PEEK(513)<>165 THEN ERROR 5")
        MeasureCall("call-rotate-cl255","B85AA5B9FF00BA0000BB0400D3C04275FB4B75F82EA30002CB",786447,;
            BasicVideoProfile.Cga,NULL,"IF PEEK(512)<>90 OR PEEK(513)<>165 THEN ERROR 5")
        MeasureCall("call-rotate-single","B85AA5B9FF00BA0000BB2000D1C04275FB4B75F82EA30002CB",6291527,;
            BasicVideoProfile.Cga,NULL,"IF PEEK(512)<>90 OR PEEK(513)<>165 THEN ERROR 5")
        MeasureCall("ram-stosw","06B800608EC0B85AA5FCBB8000BF0000B90080F3AB4B75F507CB",4194952,;
            BasicVideoProfile.Cga,NULL,"DEF SEG=&H6000:IF PEEK(0)<>90 OR PEEK(1)<>165 OR PEEK(&HFFFE)<>90 OR PEEK(&HFFFF)<>165 THEN ERROR 5")
        MeasureCall("ram-stosb","06B800608EC0B85A00FCBB8000BF0000B90080F3AA4B75F507CB",4194952,;
            BasicVideoProfile.Cga,NULL,"DEF SEG=&H6000:IF PEEK(0)<>90 OR PEEK(&H7FFF)<>90 OR PEEK(&H8000)<>0 THEN ERROR 5")
        MeasureCall("ram-movsw","1E06B800608ED8B800708EC0FCBB400031F631FFB90080F3A54B75F4071FCB",2097547,;
            BasicVideoProfile.Cga,"DEF SEG=&H6000:POKE 0,90:POKE 1,165:POKE 1234,17:POKE &HFFFF,127",;
            "DEF SEG=&H7000:IF PEEK(0)<>90 OR PEEK(1)<>165 OR PEEK(1234)<>17 OR PEEK(&HFFFF)<>127 THEN ERROR 5")
        MeasureCall("ram-movsb","1E06B800608ED8B800708EC0FCBB400031F631FFB90080F3A44B75F4071FCB",2097547,;
            BasicVideoProfile.Cga,"DEF SEG=&H6000:POKE 0,90:POKE 1,165:POKE 1234,17:POKE &H7FFF,127",;
            "DEF SEG=&H7000:IF PEEK(0)<>90 OR PEEK(1)<>165 OR PEEK(1234)<>17 OR PEEK(&H7FFF)<>127 THEN ERROR 5")
        MeasureCall("ram-cmpsw","1E06B800608ED8B800708EC0FCBB400031F631FFB90080F3A74B75F42E890E0002071FCB",2097549,;
            BasicVideoProfile.Cga,NULL,"IF PEEK(512)<>0 OR PEEK(513)<>0 THEN ERROR 5")
        MeasureCall("ram-scasw","06B800608EC0B85AA5FCBB8000BF0000B90080F2AF4B75F52E890E000207CB",4194954,;
            BasicVideoProfile.Cga,NULL,"IF PEEK(512)<>0 OR PEEK(513)<>0 THEN ERROR 5")
        MeasureCall("cga-stosw","06B800B88EC0B8AAAAFCBB0002BF0000B90020F3AB4B75F507CB",4196872,;
            BasicVideoProfile.Cga,"SCREEN 1:KEY OFF","IF POINT(0,0)<>2 OR POINT(319,0)<>2 OR POINT(0,199)<>2 THEN ERROR 5")
        MeasureCall("ega-stosw","06B800A08EC0B8FFFFFCBB0002BF0000B90020F3AB4B75F507CB",4196872,;
            BasicVideoProfile.Ega,"SCREEN 7:KEY OFF","IF POINT(0,0)<>15 OR POINT(319,0)<>15 OR POINT(0,199)<>15 THEN ERROR 5")
    END METHOD

    PRIVATE STATIC METHOD ReadCount(variableName AS STRING, defaultValue AS INT, minimum AS INT) AS INT
        VAR value := Environment.GetEnvironmentVariable(variableName)
        IF String.IsNullOrEmpty(value)
            RETURN defaultValue
        ENDIF
        VAR count := Int32.Parse(value,CultureInfo.InvariantCulture)
        Assert.InRange(count,minimum,99)
        RETURN count
    END METHOD

    PRIVATE METHOD Includes(workload AS STRING) AS LOGIC
        RETURN workload.Contains(_filter,StringComparison.OrdinalIgnoreCase)
    END METHOD

    PRIVATE METHOD MeasureProcessor() AS VOID
        IF !Includes("core-register-branch")
            RETURN
        ENDIF
        VAR processor := Basic8086{FlatCpuTestBus{}}
        VAR code := Convert.FromHexString("B85A5ABB200031C940E2FD4B75F8")
        processor:CS := 0x5000
        FOR VAR index := 0 UPTO code:Length-1
            processor:WriteByte(processor:CS,index,code[index])
        NEXT
        LOCAL execute AS Action
        execute := { =>
            processor:IP := 0
            DO WHILE processor:IP != code:Length
                processor:Step()
            ENDDO
        }
        LOCAL verify AS Action
        verify := { =>
            Assert.Equal(0x5A5A,processor:AX)
            Assert.Equal(0,processor:BX)
            Assert.Equal(0,processor:CX)
        }
        Measure("core-register-branch",4194402,execute,verify)
    END METHOD

    PRIVATE METHOD MeasureCall(workload AS STRING, code AS STRING, work AS INT64, profile AS BasicVideoProfile, prepare AS STRING?, verifySource AS STRING) AS VOID
        IF !Includes(workload)
            RETURN
        ENDIF
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
        USING VAR session := BasicSession{terminal}
        MachineCodeTests.Install(session,0x5000,0x100,code)
        IF prepare != NULL
            MachineCodeTests.Submit(session,prepare)
        ENDIF
        MachineCodeTests.Submit(session,"DEF SEG=&H5000:T%=&H100")
        LOCAL execute AS Action
        execute := { => MachineCodeTests.Submit(session,"CALL T%") }
        LOCAL verify AS Action
        verify := { =>
            MachineCodeTests.Submit(session,verifySource)
            MachineCodeTests.Submit(session,"DEF SEG=&H5000")
        }
        Measure(workload,work,execute,verify)
    END METHOD

    PRIVATE METHOD Measure(workload AS STRING, work AS INT64, execute AS Action, verify AS Action) AS VOID
        FOR VAR index := 0 UPTO _warmup-1
            execute:Invoke()
            verify:Invoke()
        NEXT
        VAR elapsed := REAL8[]{_samples}
        VAR allocations := INT64[]{_samples}
        FOR VAR index := 0 UPTO _samples-1
            VAR before := GC.GetAllocatedBytesForCurrentThread()
            VAR started := Stopwatch.GetTimestamp()
            FOR VAR invocation := 1 UPTO CallsPerSample
                execute:Invoke()
            NEXT
            elapsed[index] := Stopwatch.GetElapsedTime(started).TotalMilliseconds/CallsPerSample
            allocations[index] := (GC.GetAllocatedBytesForCurrentThread()-before)/CallsPerSample
            verify:Invoke()
        NEXT
        Array.Sort<REAL8>(elapsed)
        Array.Sort<INT64>(allocations)
        VAR middle := _samples/2
        _output:WriteLine(String.Format(CultureInfo.InvariantCulture,"CPU-BENCH|{0}|{1}|{2:F3}|{3:F3}|{4:F3}|{5}",;
            <OBJECT>{workload,work,elapsed[middle],elapsed[0],elapsed[_samples-1],allocations[middle]}))
    END METHOD
END CLASS
