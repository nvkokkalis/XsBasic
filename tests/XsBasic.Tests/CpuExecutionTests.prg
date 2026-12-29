USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS CpuExecutionTests
    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD OverlappingRepeatedByteMovesObserveEachPreviousWrite(backward AS LOGIC) AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:DS := 0x6000
        processor:ES := processor:DS
        FOR VAR index := 0 UPTO 4
            processor:WriteByte(processor:DS,index,index+1)
        NEXT
        processor:SI := IIF(backward,4,0)
        processor:DI := IIF(backward,3,1)
        processor:CX := 4
        processor:SetFlag(Basic8086.DirectionFlag,backward)
        processor:WriteWord(0,0,0xA4F3) // REP MOVSB.
        VAR budget := Basic8086ExecutionBudget{0,CancellationToken.None}
        processor:Step(budget)
        FOR VAR index := 0 UPTO 4
            Assert.Equal(IIF(backward,5,1),processor:ReadByte(processor:DS,index))
        NEXT
        Assert.Equal(0,processor:CX)
        Assert.Equal(5L,budget:Work)
    END METHOD

    [Fact];
    PUBLIC METHOD OverlappingUnalignedWordMovesReadBeforeWritingEachWord() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:DS := 0x6000
        processor:ES := processor:DS
        FOR VAR index := 0 UPTO 6
            processor:WriteByte(processor:DS,index,index+1)
        NEXT
        processor:DI := 1
        processor:CX := 3
        processor:WriteWord(0,0,0xA5F3)
        processor:Step()
        VAR expected := <INT>{1,1,2,2,4,4,6}
        FOR VAR index := 0 UPTO expected:Length-1
            Assert.Equal(expected[index],processor:ReadByte(processor:DS,index))
        NEXT
        Assert.Equal(0,processor:CX)
        Assert.Equal(6,processor:SI)
        Assert.Equal(7,processor:DI)
    END METHOD

    [Fact];
    PUBLIC METHOD RepeatComparisonsStopAtTheCorrectElementAndZeroCountDoesNothing() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:DS := 0x6000
        processor:ES := 0x7000
        processor:WriteWord(processor:DS,0,0x0201)
        processor:WriteWord(processor:ES,0,0x0901)
        processor:CX := 3
        processor:WriteWord(0,0,0xA6F3) // REPE CMPSB.
        VAR budget := Basic8086ExecutionBudget{0,CancellationToken.None}
        processor:Step(budget)
        Assert.Equal(1,processor:CX)
        Assert.Equal(2,processor:SI)
        Assert.Equal(2,processor:DI)
        Assert.False(processor:HasFlag(Basic8086.ZeroFlag))
        Assert.Equal(3L,budget:Work)

        processor:IP := 0
        processor:DI := 0
        processor:CX := 3
        processor:AL := 9
        processor:WriteWord(0,0,0xAEF2) // REPNE SCASB.
        processor:Step(budget)
        Assert.Equal(1,processor:CX)
        Assert.Equal(2,processor:DI)
        Assert.True(processor:HasFlag(Basic8086.ZeroFlag))
        Assert.Equal(6L,budget:Work)

        processor:IP := 0
        processor:CX := 0
        processor:WriteWord(0,0,0xAAF3) // REP STOSB with CX=0.
        VAR flags := processor:Flags
        processor:Step(budget)
        Assert.Equal(2,processor:DI)
        Assert.Equal(0,processor:ReadByte(processor:ES,2))
        Assert.Equal(flags,processor:Flags)
        Assert.Equal(8L,budget:Work)
    END METHOD

    [Fact];
    PUBLIC METHOD RepeatedLoadsUseTheOverriddenSegmentAndWrapInReverse() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:DS := 0x6000
        processor:ES := 0x7000
        processor:WriteWord(processor:DS,0,0x1234)
        processor:WriteWord(processor:ES,0,0xA55A)
        processor:AX := 0xAB00
        processor:SI := 1
        processor:CX := 2
        processor:SetFlag(Basic8086.DirectionFlag,TRUE)
        processor:WriteWord(0,0,0xF326) // ES override, REP.
        processor:WriteByte(0,2,0xAC) // LODSB.
        VAR budget := Basic8086ExecutionBudget{0,CancellationToken.None}
        processor:Step(budget)
        Assert.Equal(0xAB5A,processor:AX)
        Assert.Equal(65535,processor:SI)
        Assert.Equal(0,processor:CX)
        Assert.Equal(4L,budget:Work)
    END METHOD

    [Fact];
    PUBLIC METHOD PrefixAndRepeatBudgetsStopBeforeUnchargedWork() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:DS := 0x6000
        processor:ES := 0x7000
        processor:SI := 65535
        processor:DI := 65535
        processor:CX := 4
        processor:WriteByte(processor:DS,65535,0x5A)
        processor:WriteWord(processor:DS,0,0x33A5)
        processor:WriteWord(0,0,0xA4F3)
        VAR budget := Basic8086ExecutionBudget{3,CancellationToken.None}
        VAR fault := Assert.Throws<Basic8086Exception>({ => processor:Step(budget) })
        Assert.Contains("instruction limit",fault:Message)
        Assert.Equal(3L,budget:Work)
        Assert.Equal(2,processor:IP)
        Assert.Equal(2,processor:CX)
        Assert.Equal(1,processor:SI)
        Assert.Equal(1,processor:DI)
        Assert.Equal(0x5A,processor:ReadByte(processor:ES,65535))
        Assert.Equal(0xA5,processor:ReadByte(processor:ES,0))
        Assert.Equal(0,processor:ReadByte(processor:ES,1))

        processor:IP := 0
        processor:WriteWord(0,0,0x26F3)
        processor:WriteByte(0,2,0xA4)
        VAR prefixBudget := Basic8086ExecutionBudget{2,CancellationToken.None}
        Assert.Throws<Basic8086Exception>({ => processor:Step(prefixBudget) })
        Assert.Equal(2L,prefixBudget:Work)
        Assert.Equal(2,processor:IP)
        Assert.Equal(0x26,processor:LastOpcode)
        Assert.Equal(2,processor:CX)
    END METHOD

    [Fact];
    PUBLIC METHOD CancellationAtPeriodicCheckpointRetainsCompletedElements() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:ES := 0x7000
        processor:AL := 0x5A
        processor:CX := 300
        processor:WriteWord(0,0,0xAAF3)
        USING VAR cancellation := CancellationTokenSource{}
        LOCAL periodic AS Action<CancellationToken>
        periodic := { token =>
            cancellation:Cancel()
            token.ThrowIfCancellationRequested()
        }
        VAR budget := Basic8086ExecutionBudget{0,cancellation:Token,periodic}
        Assert.Throws<OperationCanceledException>({ => processor:Step(budget) })
        Assert.Equal(256L,budget:Work)
        Assert.Equal(46,processor:CX)
        Assert.Equal(254,processor:DI)
        Assert.Equal(0x5A,processor:ReadByte(processor:ES,253))
        Assert.Equal(0,processor:ReadByte(processor:ES,254))
    END METHOD

    [Fact];
    PUBLIC METHOD TrapRestartsTheRepeatAtItsPrefixWithPartialState() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:CS := 0x5000
        processor:DS := 0x6000
        processor:ES := 0x7000
        processor:SS := 0x3000
        processor:SP := 0x100
        processor:CX := 3
        processor:Flags := Basic8086.TrapFlag | Basic8086.InterruptFlag
        processor:WriteWord(processor:CS,0,0xA4F3)
        processor:WriteWord(processor:DS,0,0xA55A)
        processor:WriteWord(0,4,0x100)
        processor:WriteWord(0,6,0x4000)
        VAR budget := Basic8086ExecutionBudget{0,CancellationToken.None}
        processor:Step(budget)
        Assert.Equal(0x4000,processor:CS)
        Assert.Equal(0x100,processor:IP)
        Assert.Equal(0,processor:ReadWord(processor:SS,processor:SP))
        Assert.Equal(2,processor:CX)
        Assert.Equal(1,processor:SI)
        Assert.Equal(1,processor:DI)
        Assert.Equal(2L,budget:Work)
        processor:InterruptReturn()
        Assert.Equal(0x5000,processor:CS)
        Assert.Equal(0,processor:IP)
        processor:Step(budget)
        Assert.Equal(1,processor:CX)
        Assert.Equal(0xA55A,processor:ReadWord(processor:ES,0))
        Assert.Equal(4L,budget:Work)
    END METHOD

    [Fact];
    PUBLIC METHOD FetchUsesChangedCodeSegmentAndCurrentGuestInstructionBytes() AS VOID
        VAR processor := Basic8086{FlatCpuTestBus{}}
        processor:CS := 0x5000
        processor:WriteByte(0x5000,0,0xEA) // JMP FAR 6000:0100.
        processor:WriteWord(0x5000,1,0x100)
        processor:WriteWord(0x5000,3,0x6000)
        processor:WriteByte(0x6000,0x100,0xB8)
        processor:WriteWord(0x6000,0x101,0x1234)
        processor:Step()
        Assert.Equal(0x6000,processor:CS)
        Assert.Equal(0x100,processor:IP)
        processor:Step()
        Assert.Equal(0x1234,processor:AX)
        processor:WriteWord(0x6000,0x101,0xBEEF)
        processor:IP := 0x100
        processor:Step()
        Assert.Equal(0xBEEF,processor:AX)
    END METHOD

    [Theory];
    [InlineData(2,FALSE)];
    [InlineData(3,TRUE)];
    PUBLIC METHOD SyntheticFirmwareConsumesOneWorkUnit(limit AS INT64, succeeds AS LOGIC) AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR options := BasicSessionOptions{machineInstructionLimit := limit}
        USING VAR session := BasicSession{terminal,BasicPrinters{},FALSE,options}
        MachineCodeTests.Install(session,0x5000,0x100,"CD11CB") // INT 11h, RETF.
        MachineCodeTests.Install(session,0x5000,0x110,"CB")
        MachineCodeTests.Submit(session,"T%=&H100")
        Assert.Equal(succeeds,session:SubmitLine("CALL T%",CancellationToken.None))
        IF !succeeds
            Assert.Contains("5000:0102 Machine instruction limit exceeded",session:LastMachineDiagnostic)
        ENDIF
        MachineCodeTests.Submit(session,"T%=&H110:CALL T%")
    END METHOD
END CLASS
