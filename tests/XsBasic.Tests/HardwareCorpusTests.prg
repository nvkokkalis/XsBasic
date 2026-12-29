USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.IO.Compression
USING System.Text
USING Xunit
USING Xunit.Abstractions
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS CpuTestBus IMPLEMENTS IBasic8086Bus
    PRIVATE INITONLY _memory := Dictionary<INT,BYTE>{} AS Dictionary<INT,BYTE>
    INTERNAL PROPERTY Writes AS HashSet<INT> AUTO GET := HashSet<INT>{}
    INTERNAL PROPERTY Ports AS List<INT> AUTO GET := List<INT>{}

    INTERNAL METHOD Load(initial AS Dictionary<INT,BYTE>) AS VOID
        _memory:Clear()
        Writes:Clear()
        Ports:Clear()
        FOREACH entry AS KeyValuePair<INT,BYTE> IN initial
            _memory[entry:Key] := entry:Value
        NEXT
    END METHOD

    PUBLIC METHOD ReadMemory(address AS INT) AS BYTE
        IF _memory:TryGetValue(address,OUT VAR value)
            RETURN value
        ENDIF
        RETURN 0
    END METHOD

    PUBLIC METHOD WriteMemory(address AS INT, value AS BYTE) AS VOID
        _memory[address] := value
        Writes:Add(address)
    END METHOD

    PUBLIC METHOD ReadMemoryWord(firstAddress AS INT, secondAddress AS INT) AS INT
        RETURN (INT)ReadMemory(firstAddress) | ((INT)ReadMemory(secondAddress) << 8)
    END METHOD

    PUBLIC METHOD WriteMemoryWord(firstAddress AS INT, secondAddress AS INT, value AS INT) AS VOID
        WriteMemory(firstAddress,(BYTE)(value & 255))
        WriteMemory(secondAddress,(BYTE)((value >> 8) & 255))
    END METHOD

    PUBLIC METHOD ReadPort(port AS INT) AS BYTE
        Ports:Add(PortEvent(port,255,FALSE))
        RETURN 255
    END METHOD

    PUBLIC METHOD WritePort(port AS INT, value AS BYTE) AS VOID
        Ports:Add(PortEvent(port,value,TRUE))
    END METHOD

    INTERNAL STATIC METHOD PortEvent(port AS INT, dataValue AS INT, writing AS LOGIC) AS INT
        RETURN ((port & 0xFFFF) << 8) | (dataValue & 255) | IIF(writing,0x1000000,0)
    END METHOD
END CLASS

INTERNAL SEALED CLASS CpuCorpusResult
    INTERNAL PROPERTY Passed AS INT AUTO GET SET
    INTERNAL PROPERTY Failed AS INT AUTO GET SET
    INTERNAL PROPERTY Excluded AS INT AUTO GET SET
    INTERNAL PROPERTY Files AS INT AUTO GET SET
    INTERNAL PROPERTY Failures AS List<STRING> AUTO GET := List<STRING>{}
    INTERNAL PROPERTY Exclusions AS Dictionary<STRING,INT> AUTO GET := Dictionary<STRING,INT>{}

    INTERNAL METHOD AddFailure(message AS STRING) AS VOID
        Failed++
        IF Failures:Count < 100
            Failures:Add(message)
        ENDIF
    END METHOD

    INTERNAL METHOD Exclude(reason AS STRING) AS VOID
        Excluded++
        Exclusions:TryGetValue(reason,OUT VAR previous)
        Exclusions[reason] := previous+1
    END METHOD

    INTERNAL METHOD Summary() AS STRING
        VAR output := StringBuilder{}
        output:AppendLine(i"{Files} files, {Passed} passed, {Failed} failed, {Excluded} excluded")
        FOREACH entry AS KeyValuePair<STRING,INT> IN Exclusions
            output:AppendLine(i"{entry.Key}: {entry.Value}")
        NEXT
        FOREACH failure AS STRING IN Failures
            output:AppendLine(failure)
        NEXT
        RETURN output:ToString()
    END METHOD
END CLASS

// SingleStepTests 8086 v2 and 8088 v3, MOO 1.2. The format is
// specified at https://github.com/dbalsom/moo/blob/main/doc/moo_format_v1.md.
// Compare architectural state rather than the processor's prefetch/timing
// trace. Only the I/O transfers are extracted from the bus activity.
INTERNAL SEALED CLASS CpuCorpusReader
    PRIVATE STATIC INITONLY RegisterNames := <STRING>{"AX","BX","CX","DX","CS","SS","DS","ES","SP","BP","SI","DI","IP","FLAGS"} AS STRING[]
    PRIVATE INITONLY _bus := CpuTestBus{} AS CpuTestBus

    INTERNAL METHOD Run(filename AS STRING, result AS CpuCorpusResult) AS VOID
        USING VAR compressed := File.OpenRead(filename)
        SELF:Run(compressed,filename,result)
    END METHOD

    INTERNAL METHOD Run(compressed AS Stream, filename AS STRING, result AS CpuCorpusResult) AS VOID
        USING VAR decompressed := GZipStream{compressed,CompressionMode.Decompress,TRUE}
        USING VAR reader := BinaryReader{decompressed,Encoding.ASCII}
        VAR masks := INT[]{14}
        Array.Fill<INT>(masks,0xFFFF)
        LOCAL expectedCount := -1 AS INT
        LOCAL actualCount := 0 AS INT
        LOCAL is8088 := FALSE AS LOGIC
        LOCAL failureCount := result:Failed AS INT
        DO WHILE TRUE
            VAR tagBytes := reader:ReadBytes(4)
            IF tagBytes:Length == 0
                EXIT
            ENDIF
            IF tagBytes:Length != 4
                THROW InvalidDataException{"Incomplete MOO chunk identifier"}
            ENDIF
            VAR tag := Encoding.ASCII.GetString(tagBytes)
            VAR length := reader:ReadInt32()
            IF length < 0 .OR. length > 64*1024*1024
                THROW InvalidDataException{"Invalid MOO chunk size"}
            ENDIF
            VAR payload := reader:ReadBytes(length)
            IF payload:Length != length
                THROW EndOfStreamException{"Incomplete MOO chunk"}
            ENDIF
            USING VAR stream := MemoryStream{payload,FALSE}
            USING VAR chunk := BinaryReader{stream,Encoding.ASCII}
            SWITCH tag
            CASE "MOO "
                IF chunk:ReadByte() != 1 .OR. chunk:ReadByte() != 2
                    THROW InvalidDataException{"Expected MOO version 1.2"}
                ENDIF
                chunk:ReadUInt16()
                expectedCount := chunk:ReadInt32()
                VAR processor := Encoding.ASCII.GetString(chunk:ReadBytes(4))
                IF processor != "8086" .AND. processor != "8088"
                    THROW InvalidDataException{"Expected 8086 or 8088 tests"}
                ENDIF
                is8088 := processor == "8088"
            CASE "RMSK"
                ReadRegisters(chunk,masks)
            CASE "TEST"
                VAR index := chunk:ReadInt32()
                VAR failure := RunCase(chunk,stream:Length,masks,is8088,result)
                IF failure != NULL
                    // Retain a diagnostic from each failing opcode file,
                    // without producing millions of duplicate errors.
                    IF result:Failed == failureCount .OR. result:Failed-failureCount < 3
                        result:AddFailure(Path.GetFileName(filename)+" #"+index:ToString(CultureInfo.InvariantCulture)+" "+failure)
                    ELSE
                        result:Failed++
                    ENDIF
                ENDIF
                actualCount++
            END SWITCH
        ENDDO
        IF expectedCount != actualCount .OR. expectedCount <= 0
            THROW InvalidDataException{"MOO case count does not match the file header"}
        ENDIF
        result:Files++
    END METHOD

    PRIVATE STATIC METHOD ReadRegisters(reader AS BinaryReader, registers AS INT[]) AS VOID
        VAR present := (INT)reader:ReadUInt16()
        FOR VAR index := 0 UPTO registers:Length-1
            IF (present & (1 << index)) != 0
                registers[index] := reader:ReadUInt16()
            ENDIF
        NEXT
    END METHOD

    PRIVATE STATIC METHOD ReadState(reader AS BinaryReader, boundary AS INT64, registers AS INT[], masks AS INT[], memory AS Dictionary<INT,BYTE>) AS VOID
        DO WHILE reader:BaseStream:Position < boundary
            VAR tag := Encoding.ASCII.GetString(reader:ReadBytes(4))
            VAR endPosition := reader:BaseStream:Position+4+reader:ReadInt32()
            IF endPosition > boundary .OR. endPosition < reader:BaseStream:Position
                THROW InvalidDataException{"Invalid MOO state chunk"}
            ENDIF
            SWITCH tag
            CASE "REGS"
                ReadRegisters(reader,registers)
            CASE "RMSK"
                ReadRegisters(reader,masks)
            CASE "RAM "
                VAR entries := reader:ReadInt32()
                FOR VAR index := 1 UPTO entries
                    VAR address := reader:ReadInt32()
                    memory[address & 0xFFFFF] := reader:ReadByte()
                NEXT
            END SWITCH
            reader:BaseStream:Position := endPosition
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD ReadPorts(reader AS BinaryReader, is8088 AS LOGIC) AS List<INT>
        VAR transfers := List<INT>{}
        VAR count := reader:ReadInt32()
        LOCAL portAddress := -1 AS INT
        LOCAL portStatus := 7 AS INT
        LOCAL highLane := FALSE AS LOGIC
        FOR VAR index := 1 UPTO count
            reader:ReadByte() // Pin bitfield 0.
            VAR address := reader:ReadInt32() & 0xFFFF
            reader:ReadByte() // Segment status.
            reader:ReadByte() // Memory strobes.
            reader:ReadByte() // I/O strobes.
            VAR pinOne := (INT)reader:ReadByte()
            VAR dataValue := (INT)reader:ReadUInt16()
            VAR busStatus := (INT)reader:ReadByte() & 7
            VAR tState := reader:ReadByte()
            reader:ReadByte()
            reader:ReadByte()
            IF tState == 1
                portAddress := address
                portStatus := busStatus
                highLane := (pinOne & 1) == 0
            ENDIF
            IF tState != 3 .OR. (portStatus != 1 .AND. portStatus != 2)
                LOOP
            ENDIF
            VAR writing := portStatus == 2
            IF is8088 .OR. (portAddress & 1) == 0
                transfers:Add(CpuTestBus.PortEvent(portAddress,dataValue,writing))
            ENDIF
            IF !is8088 .AND. highLane
                transfers:Add(CpuTestBus.PortEvent(portAddress | 1,dataValue >> 8,writing))
            ENDIF
        NEXT
        RETURN transfers
    END METHOD

    PRIVATE STATIC METHOD IsPortInstruction(codeBytes AS BYTE[]) AS LOGIC
        FOREACH opcode AS BYTE IN codeBytes
            IF opcode == 0x26 .OR. opcode == 0x2E .OR. opcode == 0x36 .OR. opcode == 0x3E .OR. opcode == 0xF0 .OR. opcode == 0xF2 .OR. opcode == 0xF3
                LOOP
            ENDIF
            RETURN (opcode >= 0xE4 .AND. opcode <= 0xE7) .OR. (opcode >= 0xEC .AND. opcode <= 0xEF)
        NEXT
        RETURN FALSE
    END METHOD

    PRIVATE METHOD RunCase(reader AS BinaryReader, boundary AS INT64, fileMasks AS INT[], is8088 AS LOGIC, result AS CpuCorpusResult) AS STRING?
        VAR initial := INT[]{14}
        VAR expected := INT[]{14}
        VAR masks := (INT[])fileMasks:Clone()
        VAR initialRam := Dictionary<INT,BYTE>{}
        VAR finalRam := Dictionary<INT,BYTE>{}
        VAR codeBytes := Array.Empty<BYTE>()
        VAR name := ""
        VAR flagAddress := -1
        VAR expectedPorts := List<INT>{}
        DO WHILE reader:BaseStream:Position < boundary
            VAR tag := Encoding.ASCII.GetString(reader:ReadBytes(4))
            VAR endPosition := reader:BaseStream:Position+4+reader:ReadInt32()
            IF endPosition > boundary .OR. endPosition < reader:BaseStream:Position
                THROW InvalidDataException{"Invalid MOO test chunk"}
            ENDIF
            SWITCH tag
            CASE "NAME"
                name := Encoding.ASCII.GetString(reader:ReadBytes(reader:ReadInt32()))
            CASE "BYTS"
                codeBytes := reader:ReadBytes(reader:ReadInt32())
            CASE "INIT"
                ReadState(reader,endPosition,initial,masks,initialRam)
            CASE "FINA"
                Array.Copy(initial,expected,initial:Length)
                ReadState(reader,endPosition,expected,masks,finalRam)
            CASE "CYCL"
                IF IsPortInstruction(codeBytes)
                    expectedPorts := ReadPorts(reader,is8088)
                ENDIF
            CASE "EXCP"
                reader:ReadByte()
                flagAddress := reader:ReadInt32() & 0xFFFFF
            END SWITCH
            reader:BaseStream:Position := endPosition
        ENDDO
        IF codeBytes:Length == 0
            THROW InvalidDataException{"Missing MOO instruction bytes"}
        ENDIF
        FOR VAR index := 0 UPTO codeBytes:Length-1
            VAR address := Basic8086.PhysicalAddress(initial[4],initial[12]+index)
            IF initialRam:TryGetValue(address,OUT VAR stored) .AND. stored != codeBytes[index]
                // A captured prefetched byte may differ from RAM. This
                // requires the bus-accurate instruction queue.
                result:Exclude("Prefetched instruction differs from RAM")
                RETURN NULL
            ENDIF
            initialRam[address] := codeBytes[index]
        NEXT
        _bus:Load(initialRam)
        VAR cpu := Basic8086{_bus}
        SetRegisters(cpu,initial)
        TRY
            VAR instructionCount := name:Split(';',StringSplitOptions.RemoveEmptyEntries):Length
            FOR VAR index := 1 UPTO Math.Max(1,instructionCount)
                cpu:Step()
            NEXT
        CATCH ex AS Basic8086Exception
            RETURN name+" "+ex:Message
        END TRY
        VAR registers := GetRegisters(cpu)
        VAR differences := List<STRING>{}
        FOR VAR index := 0 UPTO registers:Length-1
            IF ((registers[index] ~ expected[index]) & masks[index]) != 0
                differences:Add(RegisterNames[index]+i"={registers[index]::X4} expected {expected[index]::X4} mask {masks[index]::X4}")
            ENDIF
        NEXT
        FOREACH entry AS KeyValuePair<INT,BYTE> IN finalRam
            VAR mask := MemoryMask(entry:Key,flagAddress,masks[13])
            VAR actual := _bus:ReadMemory(entry:Key)
            IF ((actual ~ entry:Value) & mask) != 0
                differences:Add(i"RAM[{entry:Key::X5}]={actual::X2} expected {entry:Value::X2}")
            ENDIF
        NEXT
        FOREACH address AS INT IN _bus:Writes
            IF !finalRam:ContainsKey(address)
                initialRam:TryGetValue(address,OUT VAR oldByte)
                IF _bus:ReadMemory(address) != oldByte
                    differences:Add(i"Unexpected write at {address::X5}")
                ENDIF
            ENDIF
        NEXT
        IF !Enumerable.SequenceEqual<INT>(_bus:Ports,expectedPorts)
            differences:Add("I/O "+String.Join<INT>(",",_bus:Ports)+" expected "+String.Join<INT>(",",expectedPorts))
        ENDIF
        IF differences:Count > 0
            RETURN name+" bytes "+Convert.ToHexString(codeBytes)+" "+String.Join(", ",differences)+" initial "+String.Join<INT>(",",initial)
        ENDIF
        result:Passed++
        RETURN NULL
    END METHOD

    PRIVATE STATIC METHOD MemoryMask(address AS INT, flagAddress AS INT, flagMask AS INT) AS INT
        IF flagAddress >= 0
            IF address == flagAddress
                RETURN flagMask & 255
            ELSEIF address == ((flagAddress+1) & 0xFFFFF)
                RETURN (flagMask >> 8) & 255
            ENDIF
        ENDIF
        RETURN 255
    END METHOD

    PRIVATE STATIC METHOD SetRegisters(cpu AS Basic8086, values AS INT[]) AS VOID
        cpu:AX := values[0]
        cpu:BX := values[1]
        cpu:CX := values[2]
        cpu:DX := values[3]
        cpu:CS := values[4]
        cpu:SS := values[5]
        cpu:DS := values[6]
        cpu:ES := values[7]
        cpu:SP := values[8]
        cpu:BP := values[9]
        cpu:SI := values[10]
        cpu:DI := values[11]
        cpu:IP := values[12]
        cpu:Flags := values[13]
    END METHOD

    PRIVATE STATIC METHOD GetRegisters(cpu AS Basic8086) AS INT[]
        RETURN <INT>{cpu:AX,cpu:BX,cpu:CX,cpu:DX,cpu:CS,cpu:SS,cpu:DS,cpu:ES,cpu:SP,cpu:BP,cpu:SI,cpu:DI,cpu:IP,cpu:Flags}
    END METHOD
END CLASS

[Collection("CPU verification")];
PUBLIC CLASS HardwareCorpusTests
    PRIVATE INITONLY _output AS ITestOutputHelper

    PUBLIC CONSTRUCTOR(output AS ITestOutputHelper)
        _output := output
    END CONSTRUCTOR

    [Theory];
    [InlineData("8086")];
    [InlineData("8088")];
    PUBLIC METHOD BundledHardwareFixtures(cpuName AS STRING) AS VOID
        VAR result := CpuCorpusResult{}
        VAR corpus := CpuCorpusReader{}
        VAR filename := Path.Combine(AppContext.BaseDirectory,"Fixtures","Cpu",cpuName+".zip")
        USING VAR archive := ZipFile.OpenRead(filename)
        FOREACH entry AS ZipArchiveEntry IN archive:Entries
            USING VAR compressed := entry:Open()
            corpus:Run(compressed,entry:FullName,result)
        NEXT
        _output:WriteLine(result:Summary())
        Assert.Equal(334,result:Files)
        Assert.Equal(13270,result:Passed)
        Assert.True(result:Failed == 0 .AND. result:Excluded == 0,result:Summary())
    END METHOD

    [Theory];
    [InlineData("8086")];
    [InlineData("8088")];
    PUBLIC METHOD ExternalCorpus(cpuName AS STRING) AS VOID
        VAR root := Environment.GetEnvironmentVariable("XSBASIC_CPU_CORPUS")
        IF String.IsNullOrEmpty(root)
            RETURN
        ENDIF
        VAR profile := Environment.GetEnvironmentVariable("XSBASIC_CPU_PROFILE") ?? "minimal"
        VAR pathName := Path.Combine(root,cpuName)
        VAR directories := <STRING>{Path.Combine(pathName,profile,"core"),Path.Combine(pathName,"full","supplemental")}
        VAR result := CpuCorpusResult{}
        VAR corpus := CpuCorpusReader{}
        VAR fileFilter := Environment.GetEnvironmentVariable("XSBASIC_CPU_FILTER") ?? "*.MOO.gz"
        FOREACH folder AS STRING IN directories
            FOREACH filename AS STRING IN Directory.EnumerateFiles(folder,fileFilter):OrderBy({ item => item },StringComparer.Ordinal)
                corpus:Run(filename,result)
            NEXT
        NEXT
        _output:WriteLine(result:Summary())
        IF fileFilter == "*.MOO.gz"
            Assert.Equal(334,result:Files)
            Assert.Equal(IIF(profile == "full",1362516,13270),result:Passed+result:Failed+result:Excluded)
            Assert.Equal(0,result:Excluded)
        ENDIF
        Assert.True(result:Passed > 0 .AND. result:Failed == 0,result:Summary())
    END METHOD
END CLASS

PUBLIC CLASS CpuControlTests
    [Fact];
    PUBLIC METHOD SingleStepTrapsUseTheGuestStackAndIretRestoresFlags() AS VOID
        VAR processor := Basic8086{CpuTestBus{}}
        processor:CS := 0x1000
        processor:SS := 0x2000
        processor:SP := 0x8000
        processor:AX := 0x2000
        processor:Flags := Basic8086.TrapFlag | Basic8086.InterruptFlag
        processor:WriteWord(processor:CS,0,0xD08E) // MOV SS,AX.
        processor:WriteByte(processor:CS,2,0x90)
        processor:WriteWord(0,4,0x100)
        processor:WriteWord(0,6,0x3000)
        processor:WriteByte(0x3000,0x100,0xCF)
        processor:Step()
        Assert.Equal(0x1000,processor:CS)
        Assert.Equal(2,processor:IP)
        processor:Step()
        Assert.Equal(0x3000,processor:CS)
        Assert.Equal(0x100,processor:IP)
        Assert.Equal(0x7FFA,processor:SP)
        Assert.Equal(3,processor:ReadWord(processor:SS,processor:SP))
        Assert.False(processor:HasFlag(Basic8086.TrapFlag | Basic8086.InterruptFlag))
        processor:Step()
        Assert.Equal(0x1000,processor:CS)
        Assert.Equal(3,processor:IP)
        Assert.Equal(0x8000,processor:SP)
        Assert.True(processor:HasFlag(Basic8086.TrapFlag))
    END METHOD

    [Fact];
    PUBLIC METHOD WaitCompletesWithoutACoprocessorAndHaltResumesAtTheNextInstruction() AS VOID
        VAR processor := Basic8086{CpuTestBus{}}
        processor:CS := 0x1000
        processor:SS := 0x2000
        processor:SP := 0x8000
        processor:Flags := Basic8086.InterruptFlag
        processor:WriteWord(processor:CS,0,0xF49B) // WAIT and HLT.
        processor:WriteWord(0,0x80,0)
        processor:WriteWord(0,0x82,0x3000)
        processor:WriteByte(0x3000,0,0xCF)
        processor:Step()
        Assert.Equal(1,processor:IP)
        processor:Step()
        Assert.True(processor:Halted)
        processor:Step()
        Assert.Equal(2,processor:IP)
        processor:Interrupt(0x20)
        Assert.False(processor:Halted)
        processor:Step()
        Assert.Equal(0x1000,processor:CS)
        Assert.Equal(2,processor:IP)
        Assert.Equal(0x8000,processor:SP)
    END METHOD
END CLASS
