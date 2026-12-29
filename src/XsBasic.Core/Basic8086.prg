USING System
USING System.Globalization
USING System.Runtime.CompilerServices
USING System.Threading
NAMESPACE XsBasic.Core

// The processor has no dependency on the BASIC runtime or host devices.
INTERNAL INTERFACE IBasic8086Bus
    METHOD ReadMemory(address AS INT) AS BYTE
    METHOD WriteMemory(address AS INT, value AS BYTE) AS VOID
    // The CPU supplies both wrapped physical addresses in transfer order.
    METHOD ReadMemoryWord(firstAddress AS INT, secondAddress AS INT) AS INT
    METHOD WriteMemoryWord(firstAddress AS INT, secondAddress AS INT, value AS INT) AS VOID
    METHOD ReadPort(port AS INT) AS BYTE
    METHOD WritePort(port AS INT, value AS BYTE) AS VOID
END INTERFACE

INTERNAL SEALED CLASS Basic8086Exception INHERIT InvalidOperationException
    INTERNAL PROPERTY CodeSegment AS INT AUTO GET
    INTERNAL PROPERTY InstructionPointer AS INT AUTO GET
    INTERNAL PROPERTY Opcode AS INT AUTO GET

    INTERNAL CONSTRUCTOR(codeSegment AS INT, instructionPointer AS INT, opcode AS INT, reason AS STRING)
        SUPER(codeSegment:ToString("X4",CultureInfo.InvariantCulture)+":"+instructionPointer:ToString("X4",CultureInfo.InvariantCulture)+" "+reason)
        SELF:CodeSegment := codeSegment
        SELF:InstructionPointer := instructionPointer
        SELF:Opcode := opcode
    END CONSTRUCTOR
END CLASS

// Each instruction, prefix, additional string element and synthetic
// firmware entry consumes one work unit. The ordinary checkpoint is
// a typed call; only the periodic host work uses a delegate.
INTERNAL SEALED CLASS Basic8086ExecutionBudget
    PRIVATE INITONLY _limit AS INT64
    PRIVATE INITONLY _cancellation AS CancellationToken
    PRIVATE INITONLY _periodic AS Action<CancellationToken>?
    PRIVATE _work AS INT64

    INTERNAL PROPERTY Work AS INT64 => _work

    INTERNAL CONSTRUCTOR(limit AS INT64, cancellation AS CancellationToken, periodic := NULL AS Action<CancellationToken>?)
        _limit := limit
        _cancellation := cancellation
        _periodic := periodic
    END CONSTRUCTOR

    [MethodImpl(MethodImplOptions.AggressiveInlining)];
    INTERNAL METHOD Advance(processor AS Basic8086) AS VOID
        _cancellation.ThrowIfCancellationRequested()
        IF _limit != 0 .AND. _work >= _limit
            LimitExceeded(processor)
        ENDIF
        _work++
        IF (_work & 255) == 0
            _periodic?:Invoke(_cancellation)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD LimitExceeded(processor AS Basic8086) AS VOID
        THROW Basic8086Exception{processor:CS,processor:IP,processor:LastOpcode,"Machine instruction limit exceeded"}
    END METHOD
END CLASS

// A decoded ModR/M operand retains its effective address, including the
// default or overridden segment, until the instruction has completed.
INTERNAL STRUCT Basic8086Operand
    INTERNAL IsRegister AS LOGIC
    INTERNAL RegisterIndex AS INT
    INTERNAL SegmentValue AS INT
    INTERNAL OffsetValue AS INT
END STRUCT

INTERNAL SEALED PARTIAL CLASS Basic8086
    INTERNAL CONST CarryFlag := 0x0001 AS INT
    INTERNAL CONST ParityFlag := 0x0004 AS INT
    INTERNAL CONST AuxiliaryFlag := 0x0010 AS INT
    INTERNAL CONST ZeroFlag := 0x0040 AS INT
    INTERNAL CONST SignFlag := 0x0080 AS INT
    INTERNAL CONST TrapFlag := 0x0100 AS INT
    INTERNAL CONST InterruptFlag := 0x0200 AS INT
    INTERNAL CONST DirectionFlag := 0x0400 AS INT
    INTERNAL CONST OverflowFlag := 0x0800 AS INT
    PRIVATE CONST DefinedFlags := 0x0FD5 AS INT

    PRIVATE INITONLY _bus AS IBasic8086Bus
    PRIVATE INITONLY _registers := INT[]{8} AS INT[]
    PRIVATE INITONLY _segments := INT[]{4} AS INT[]
    PRIVATE _codeBase AS INT
    PRIVATE _ip AS INT
    PRIVATE _flags := 0xF002 AS INT
    PRIVATE _segmentOverride AS INT
    PRIVATE _repeatPrefix AS INT
    PRIVATE _instructionIp AS INT
    PRIVATE _instructionCs AS INT
    PRIVATE _interruptTaken AS LOGIC
    PRIVATE _inhibitTrap AS LOGIC

    INTERNAL PROPERTY Halted AS LOGIC AUTO GET PRIVATE SET
    INTERNAL PROPERTY LastOpcode AS INT AUTO GET PRIVATE SET
    // Hosts can validate automatic accesses to a stack they have lent
    // to the processor. Other stacks remain ordinary guest memory.
    INTERNAL PROPERTY StackAccess AS Action<INT,INT>? AUTO GET SET

    INTERNAL CONSTRUCTOR(bus AS IBasic8086Bus)
        _bus := bus
    END CONSTRUCTOR

    INTERNAL PROPERTY AX AS INT
        GET
            RETURN _registers[0]
        END GET
        SET
            _registers[0] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY CX AS INT
        GET
            RETURN _registers[1]
        END GET
        SET
            _registers[1] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY DX AS INT
        GET
            RETURN _registers[2]
        END GET
        SET
            _registers[2] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY BX AS INT
        GET
            RETURN _registers[3]
        END GET
        SET
            _registers[3] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY SP AS INT
        GET
            RETURN _registers[4]
        END GET
        SET
            _registers[4] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY BP AS INT
        GET
            RETURN _registers[5]
        END GET
        SET
            _registers[5] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY SI AS INT
        GET
            RETURN _registers[6]
        END GET
        SET
            _registers[6] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY DI AS INT
        GET
            RETURN _registers[7]
        END GET
        SET
            _registers[7] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY ES AS INT
        GET
            RETURN _segments[0]
        END GET
        SET
            _segments[0] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY CS AS INT
        GET
            RETURN _segments[1]
        END GET
        SET
            WriteSegment(1,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY SS AS INT
        GET
            RETURN _segments[2]
        END GET
        SET
            _segments[2] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY DS AS INT
        GET
            RETURN _segments[3]
        END GET
        SET
            _segments[3] := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY AL AS INT
        GET
            RETURN ReadRegister(0,FALSE)
        END GET
        SET
            WriteRegister(0,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY CL AS INT
        GET
            RETURN ReadRegister(1,FALSE)
        END GET
        SET
            WriteRegister(1,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY DL AS INT
        GET
            RETURN ReadRegister(2,FALSE)
        END GET
        SET
            WriteRegister(2,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY BL AS INT
        GET
            RETURN ReadRegister(3,FALSE)
        END GET
        SET
            WriteRegister(3,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY AH AS INT
        GET
            RETURN ReadRegister(4,FALSE)
        END GET
        SET
            WriteRegister(4,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY CH AS INT
        GET
            RETURN ReadRegister(5,FALSE)
        END GET
        SET
            WriteRegister(5,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY DH AS INT
        GET
            RETURN ReadRegister(6,FALSE)
        END GET
        SET
            WriteRegister(6,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY BH AS INT
        GET
            RETURN ReadRegister(7,FALSE)
        END GET
        SET
            WriteRegister(7,FALSE,VALUE)
        END SET
    END PROPERTY

    INTERNAL PROPERTY IP AS INT
        GET
            RETURN _ip
        END GET
        SET
            _ip := VALUE & 0xFFFF
        END SET
    END PROPERTY

    INTERNAL PROPERTY Flags AS INT
        GET
            RETURN _flags
        END GET
        SET
            // The original 8086/8088 sets the high reserved bits and
            // bit 1, and clears reserved bits 3 and 5.
            _flags := (VALUE & DefinedFlags) | 0xF002
        END SET
    END PROPERTY

    INTERNAL METHOD ReadRegister(index AS INT, wide AS LOGIC) AS INT
        IF wide
            RETURN _registers[index]
        ENDIF
        RETURN (_registers[index & 3] >> IIF(index < 4,0,8)) & 255
    END METHOD

    INTERNAL METHOD WriteRegister(index AS INT, wide AS LOGIC, registerValue AS INT) AS VOID
        IF wide
            _registers[index] := registerValue & 0xFFFF
        ELSE
            VAR shift := IIF(index < 4,0,8)
            VAR slot := index & 3
            _registers[slot] := (_registers[slot] & ~(255 << shift)) | ((registerValue & 255) << shift)
        ENDIF
    END METHOD

    INTERNAL METHOD ReadSegment(index AS INT) AS INT
        RETURN _segments[index]
    END METHOD

    INTERNAL METHOD WriteSegment(index AS INT, segmentValue AS INT) AS VOID
        _segments[index] := segmentValue & 0xFFFF
        IF index == 1
            _codeBase := _segments[index] << 4
        ENDIF
    END METHOD

    INTERNAL METHOD HasFlag(mask AS INT) AS LOGIC
        RETURN (_flags & mask) != 0
    END METHOD

    INTERNAL METHOD SetFlag(mask AS INT, enabled AS LOGIC) AS VOID
        IF enabled
            _flags := _flags | mask
        ELSE
            _flags := _flags & ~mask
        ENDIF
    END METHOD

    INTERNAL STATIC METHOD PhysicalAddress(segmentValue AS INT, offsetValue AS INT) AS INT
        RETURN ((segmentValue << 4)+(offsetValue & 0xFFFF)) & 0xFFFFF
    END METHOD

    INTERNAL METHOD ReadByte(segmentValue AS INT, offsetValue AS INT) AS INT
        RETURN (INT)_bus:ReadMemory(PhysicalAddress(segmentValue,offsetValue))
    END METHOD

    INTERNAL METHOD WriteByte(segmentValue AS INT, offsetValue AS INT, byteValue AS INT) AS VOID
        _bus:WriteMemory(PhysicalAddress(segmentValue,offsetValue),(BYTE)(byteValue & 255))
    END METHOD

    PRIVATE METHOD ReadPhysicalWord(address AS INT) AS INT
        RETURN _bus:ReadMemoryWord(address & 0xFFFFF,(address+1) & 0xFFFFF)
    END METHOD

    INTERNAL METHOD ReadWord(segmentValue AS INT, offsetValue AS INT) AS INT
        // The second byte wraps the 16-bit offset independently of
        // the 20-bit physical address adder on both original CPUs.
        RETURN _bus:ReadMemoryWord(PhysicalAddress(segmentValue,offsetValue),PhysicalAddress(segmentValue,offsetValue+1))
    END METHOD

    INTERNAL METHOD WriteWord(segmentValue AS INT, offsetValue AS INT, wordValue AS INT) AS VOID
        _bus:WriteMemoryWord(PhysicalAddress(segmentValue,offsetValue),PhysicalAddress(segmentValue,offsetValue+1),wordValue)
    END METHOD

    PRIVATE METHOD FetchByte() AS INT
        VAR result := (INT)_bus:ReadMemory((_codeBase+_ip) & 0xFFFFF)
        _ip := (_ip+1) & 0xFFFF
        RETURN result
    END METHOD

    PRIVATE METHOD FetchWord() AS INT
        VAR lowByte := FetchByte()
        RETURN lowByte | (FetchByte() << 8)
    END METHOD

    PRIVATE STATIC METHOD SignedByte(byteValue AS INT) AS INT
        RETURN IIF((byteValue & 128) != 0,byteValue-256,byteValue)
    END METHOD

    PRIVATE STATIC METHOD SignedWord(wordValue AS INT) AS INT
        RETURN IIF((wordValue & 0x8000) != 0,wordValue-65536,wordValue)
    END METHOD

    PRIVATE METHOD SegmentFor(defaultIndex AS INT) AS INT
        RETURN _segments[IIF(_segmentOverride >= 0,_segmentOverride,defaultIndex)]
    END METHOD

    PRIVATE METHOD DecodeOperand(regField OUT INT) AS Basic8086Operand
        VAR modrm := FetchByte()
        VAR mode := modrm >> 6
        VAR rm := modrm & 7
        regField := (modrm >> 3) & 7
        LOCAL operand := Basic8086Operand{} AS Basic8086Operand
        IF mode == 3
            operand:IsRegister := TRUE
            operand:RegisterIndex := rm
            RETURN operand
        ENDIF
        LOCAL address AS INT
        LOCAL defaultSegment := 3 AS INT
        SWITCH rm
        CASE 0
            address := BX+SI
        CASE 1
            address := BX+DI
        CASE 2
            address := BP+SI
            defaultSegment := 2
        CASE 3
            address := BP+DI
            defaultSegment := 2
        CASE 4
            address := SI
        CASE 5
            address := DI
        CASE 6
            IF mode == 0
                address := FetchWord()
            ELSE
                address := BP
                defaultSegment := 2
            ENDIF
        OTHERWISE
            address := BX
        END SWITCH
        IF mode == 1
            address += SignedByte(FetchByte())
        ELSEIF mode == 2
            address += FetchWord()
        ENDIF
        operand:SegmentValue := SegmentFor(defaultSegment)
        operand:OffsetValue := address & 0xFFFF
        RETURN operand
    END METHOD

    PRIVATE METHOD ReadOperand(operand AS Basic8086Operand, wide AS LOGIC) AS INT
        IF operand:IsRegister
            RETURN ReadRegister(operand:RegisterIndex,wide)
        ELSEIF wide
            RETURN ReadWord(operand:SegmentValue,operand:OffsetValue)
        ENDIF
        RETURN ReadByte(operand:SegmentValue,operand:OffsetValue)
    END METHOD

    PRIVATE METHOD WriteOperand(operand AS Basic8086Operand, wide AS LOGIC, operandValue AS INT) AS VOID
        IF operand:IsRegister
            WriteRegister(operand:RegisterIndex,wide,operandValue)
        ELSEIF wide
            WriteWord(operand:SegmentValue,operand:OffsetValue,operandValue)
        ELSE
            WriteByte(operand:SegmentValue,operand:OffsetValue,operandValue)
        ENDIF
    END METHOD

    PRIVATE METHOD ReadFarPointer(operand AS Basic8086Operand, offsetValue OUT INT, segmentValue OUT INT) AS VOID
        IF operand:IsRegister
            Fault("A far pointer requires a memory operand")
        ENDIF
        offsetValue := ReadWord(operand:SegmentValue,operand:OffsetValue)
        segmentValue := ReadWord(operand:SegmentValue,operand:OffsetValue+2)
    END METHOD

    INTERNAL METHOD Push(wordValue AS INT) AS VOID
        SP -= 2
        StackAccess?:Invoke(SS,SP)
        WriteWord(SS,SP,wordValue)
    END METHOD

    INTERNAL METHOD Pop() AS INT
        StackAccess?:Invoke(SS,SP)
        VAR result := ReadWord(SS,SP)
        SP += 2
        RETURN result
    END METHOD

    INTERNAL METHOD Interrupt(vector AS INT) AS VOID
        // An 8086 divide exception also saves the IP after the instruction.
        // The vector words are read before any interrupt stack writes.
        VAR targetIp := ReadPhysicalWord(vector*4)
        VAR targetCs := ReadPhysicalWord(vector*4+2)
        Push(Flags)
        _flags := _flags & ~(InterruptFlag | TrapFlag)
        Push(CS)
        Push(IP)
        IP := targetIp
        CS := targetCs
        _interruptTaken := TRUE
        Halted := FALSE
    END METHOD

    INTERNAL METHOD InterruptReturn() AS VOID
        IP := Pop()
        CS := Pop()
        Flags := Pop()
    END METHOD

    INTERNAL METHOD Step(budget := NULL AS Basic8086ExecutionBudget?) AS VOID
        IF Halted
            RETURN
        ENDIF
        budget?:Advance(SELF)
        _instructionCs := CS
        _instructionIp := IP
        _segmentOverride := -1
        _repeatPrefix := 0
        _interruptTaken := FALSE
        _inhibitTrap := FALSE
        VAR singleStep := HasFlag(TrapFlag)
        // Prefixes are processed in byte order. Charge even a stream
        // consisting entirely of prefixes against the host work budget.
        LastOpcode := FetchByte()
        DO WHILE (LastOpcode & 0xE7) == 0x26 .OR. (LastOpcode & 0xFC) == 0xF0
            IF LastOpcode < 0xF0
                // Bits 3 and 4 select ES, CS, SS or DS.
                _segmentOverride := (LastOpcode >> 3) & 3
            ELSEIF LastOpcode >= 0xF2
                _repeatPrefix := LastOpcode
            ENDIF
            // The single-threaded bus also accepts the original LOCK aliases.
            budget?:Advance(SELF)
            LastOpcode := FetchByte()
        ENDDO
        ExecuteInstruction(LastOpcode,budget,singleStep)
        IF singleStep .AND. !_interruptTaken .AND. !_inhibitTrap
            Interrupt(1)
        ENDIF
    END METHOD

    PRIVATE METHOD Fault(reason AS STRING) AS VOID
        THROW Basic8086Exception{_instructionCs,_instructionIp,LastOpcode,reason}
    END METHOD
END CLASS
