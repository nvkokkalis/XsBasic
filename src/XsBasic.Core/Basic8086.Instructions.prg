USING System
USING System.Runtime.CompilerServices
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS Basic8086
    PRIVATE METHOD ExecuteInstruction(opcode AS INT, budget AS Basic8086ExecutionBudget?, singleStep AS LOGIC) AS VOID
        // All opcode families share a single decoder. The original alias
        // encodings are listed alongside their regular instruction forms.
        SWITCH opcode
        CASE 0x00
        CASE 0x01
        CASE 0x02
        CASE 0x03
        CASE 0x04
        CASE 0x05
        CASE 0x08
        CASE 0x09
        CASE 0x0A
        CASE 0x0B
        CASE 0x0C
        CASE 0x0D
        CASE 0x10
        CASE 0x11
        CASE 0x12
        CASE 0x13
        CASE 0x14
        CASE 0x15
        CASE 0x18
        CASE 0x19
        CASE 0x1A
        CASE 0x1B
        CASE 0x1C
        CASE 0x1D
        CASE 0x20
        CASE 0x21
        CASE 0x22
        CASE 0x23
        CASE 0x24
        CASE 0x25
        CASE 0x28
        CASE 0x29
        CASE 0x2A
        CASE 0x2B
        CASE 0x2C
        CASE 0x2D
        CASE 0x30
        CASE 0x31
        CASE 0x32
        CASE 0x33
        CASE 0x34
        CASE 0x35
        CASE 0x38
        CASE 0x39
        CASE 0x3A
        CASE 0x3B
        CASE 0x3C
        CASE 0x3D
            ExecuteArithmetic(opcode)
        CASE 0x40
        CASE 0x41
        CASE 0x42
        CASE 0x43
        CASE 0x44
        CASE 0x45
        CASE 0x46
        CASE 0x47
        CASE 0x48
        CASE 0x49
        CASE 0x4A
        CASE 0x4B
        CASE 0x4C
        CASE 0x4D
        CASE 0x4E
        CASE 0x4F
            VAR index := opcode & 7
            WriteRegister(index,TRUE,Increment(ReadRegister(index,TRUE),(opcode & 8) != 0,TRUE))
        CASE 0x50
        CASE 0x51
        CASE 0x52
        CASE 0x53
        CASE 0x54
        CASE 0x55
        CASE 0x56
        CASE 0x57
            VAR index := opcode & 7
            // PUSH SP on the 8086 stores the already decremented SP.
            Push(IIF(index == 4,SP-2,ReadRegister(index,TRUE)))
        CASE 0x58
        CASE 0x59
        CASE 0x5A
        CASE 0x5B
        CASE 0x5C
        CASE 0x5D
        CASE 0x5E
        CASE 0x5F
            WriteRegister(opcode & 7,TRUE,Pop())
        CASE 0x60
        CASE 0x61
        CASE 0x62
        CASE 0x63
        CASE 0x64
        CASE 0x65
        CASE 0x66
        CASE 0x67
        CASE 0x68
        CASE 0x69
        CASE 0x6A
        CASE 0x6B
        CASE 0x6C
        CASE 0x6D
        CASE 0x6E
        CASE 0x6F
        CASE 0x70
        CASE 0x71
        CASE 0x72
        CASE 0x73
        CASE 0x74
        CASE 0x75
        CASE 0x76
        CASE 0x77
        CASE 0x78
        CASE 0x79
        CASE 0x7A
        CASE 0x7B
        CASE 0x7C
        CASE 0x7D
        CASE 0x7E
        CASE 0x7F
            // Before the 80186 these encodings share the Jcc decoder.
            VAR displacement := SignedByte(FetchByte())
            IF Condition(opcode & 15)
                IP += displacement
            ENDIF
        CASE 0x90
        CASE 0x91
        CASE 0x92
        CASE 0x93
        CASE 0x94
        CASE 0x95
        CASE 0x96
        CASE 0x97
            VAR index := opcode & 7
            VAR saved := AX
            AX := ReadRegister(index,TRUE)
            WriteRegister(index,TRUE,saved)
        CASE 0xB0
        CASE 0xB1
        CASE 0xB2
        CASE 0xB3
        CASE 0xB4
        CASE 0xB5
        CASE 0xB6
        CASE 0xB7
        CASE 0xB8
        CASE 0xB9
        CASE 0xBA
        CASE 0xBB
        CASE 0xBC
        CASE 0xBD
        CASE 0xBE
        CASE 0xBF
            VAR wide := (opcode & 8) != 0
            WriteRegister(opcode & 7,wide,FetchImmediate(wide))
        CASE 0xD8
        CASE 0xD9
        CASE 0xDA
        CASE 0xDB
        CASE 0xDC
        CASE 0xDD
        CASE 0xDE
        CASE 0xDF
            // ESC performs an address calculation and, for a memory
            // operand, a word read. There is no attached 8087.
            VAR operand := DecodeOperand(OUT NULL)
            IF !operand:IsRegister
                ReadOperand(operand,TRUE)
            ENDIF
        CASE 0x06
        CASE 0x0E
        CASE 0x16
        CASE 0x1E
            Push(ReadSegment(opcode >> 3))
        CASE 0x07
        CASE 0x0F
        CASE 0x17
        CASE 0x1F
            WriteSegment(opcode >> 3,Pop())
            _inhibitTrap := opcode == 0x17
        CASE 0x27
            AdjustDecimal(FALSE)
        CASE 0x2F
            AdjustDecimal(TRUE)
        CASE 0x37
            AdjustAscii(FALSE)
        CASE 0x3F
            AdjustAscii(TRUE)
        CASE 0x80
        CASE 0x81
        CASE 0x82
        CASE 0x83
            ExecuteImmediateArithmetic(opcode)
        CASE 0x84
        CASE 0x85
            VAR wide := (opcode & 1) != 0
            VAR operand := DecodeOperand(OUT VAR index)
            LogicalValue(ReadOperand(operand,wide) & ReadRegister(index,wide),wide)
        CASE 0x86
        CASE 0x87
            VAR wide := (opcode & 1) != 0
            VAR operand := DecodeOperand(OUT VAR index)
            VAR saved := ReadOperand(operand,wide)
            WriteOperand(operand,wide,ReadRegister(index,wide))
            WriteRegister(index,wide,saved)
        CASE 0x88
        CASE 0x89
        CASE 0x8A
        CASE 0x8B
            ExecuteMove(opcode)
        CASE 0x8C
        CASE 0x8E
            ExecuteSegmentMove(opcode)
        CASE 0x8D
            VAR operand := DecodeOperand(OUT VAR index)
            IF operand:IsRegister
                Fault("LEA requires a memory operand")
            ENDIF
            WriteRegister(index,TRUE,operand:OffsetValue)
        CASE 0x8F
            VAR operand := DecodeOperand(OUT VAR operation)
            IF operation != 0
                Fault("Unsupported POP encoding")
            ENDIF
            WriteOperand(operand,TRUE,Pop())
        CASE 0x98
            AX := SignedByte(AL)
        CASE 0x99
            DX := IIF((AX & 0x8000) != 0,0xFFFF,0)
        CASE 0x9A
            VAR targetIp := FetchWord()
            VAR targetCs := FetchWord()
            Push(CS)
            Push(IP)
            CS := targetCs
            IP := targetIp
        CASE 0x9B
            // With no coprocessor holding TEST active, WAIT completes.
            NOP
        CASE 0x9C
            Push(Flags)
        CASE 0x9D
            Flags := Pop()
        CASE 0x9E
            Flags := (Flags & ~0xD5) | (AH & 0xD5)
        CASE 0x9F
            AH := Flags & 255
        CASE 0xA0
        CASE 0xA1
        CASE 0xA2
        CASE 0xA3
            ExecuteDirectMove(opcode)
        CASE 0xA4
        CASE 0xA5
        CASE 0xA6
        CASE 0xA7
        CASE 0xAA
        CASE 0xAB
        CASE 0xAC
        CASE 0xAD
        CASE 0xAE
        CASE 0xAF
            ExecuteString(opcode,budget,singleStep)
        CASE 0xA8
        CASE 0xA9
            VAR wide := (opcode & 1) != 0
            LogicalValue(ReadRegister(0,wide) & FetchImmediate(wide),wide)
        CASE 0xC0
        CASE 0xC1
        CASE 0xC2
        CASE 0xC3
        CASE 0xC8
        CASE 0xC9
        CASE 0xCA
        CASE 0xCB
            LOCAL adjustment := 0 AS INT
            IF (opcode & 1) == 0
                adjustment := FetchWord()
            ENDIF
            IP := Pop()
            IF (opcode & 8) != 0
                CS := Pop()
            ENDIF
            SP += adjustment
        CASE 0xC4
        CASE 0xC5
            VAR operand := DecodeOperand(OUT VAR index)
            ReadFarPointer(operand,OUT VAR targetIp,OUT VAR targetSegment)
            WriteRegister(index,TRUE,targetIp)
            WriteSegment(IIF(opcode == 0xC4,0,3),targetSegment)
        CASE 0xC6
        CASE 0xC7
            VAR wide := (opcode & 1) != 0
            VAR operand := DecodeOperand(OUT VAR operation)
            IF operation != 0
                Fault("Unsupported MOV encoding")
            ENDIF
            WriteOperand(operand,wide,FetchImmediate(wide))
        CASE 0xCC
            Interrupt(3)
        CASE 0xCD
            Interrupt(FetchByte())
        CASE 0xCE
            IF HasFlag(OverflowFlag)
                Interrupt(4)
            ENDIF
        CASE 0xCF
            InterruptReturn()
        CASE 0xD0
        CASE 0xD1
        CASE 0xD2
        CASE 0xD3
            VAR wide := (opcode & 1) != 0
            VAR operand := DecodeOperand(OUT VAR operation)
            VAR count := IIF((opcode & 2) != 0,CL,1)
            VAR operandValue := ReadOperand(operand,wide)
            IF count == 1
                WriteOperand(operand,wide,ShiftRotateOne(operation,operandValue,wide))
            ELSEIF count != 0
                WriteOperand(operand,wide,ShiftRotate(operation,operandValue,count,wide))
            ENDIF
        CASE 0xD4
            AdjustAfterMultiply(FetchByte())
        CASE 0xD5
            AdjustBeforeDivide(FetchByte())
        CASE 0xD6
            AL := IIF(HasFlag(CarryFlag),255,0)
        CASE 0xD7
            AL := ReadByte(SegmentFor(3),BX+AL)
        CASE 0xE0
        CASE 0xE1
        CASE 0xE2
        CASE 0xE3
            ExecuteLoop(opcode)
        CASE 0xE4
        CASE 0xE5
        CASE 0xE6
        CASE 0xE7
            ExecutePort(opcode,FetchByte())
        CASE 0xE8
            VAR displacement := FetchWord()
            Push(IP)
            IP += displacement
        CASE 0xE9
            VAR displacement := FetchWord()
            IP += displacement
        CASE 0xEA
            VAR targetIp := FetchWord()
            CS := FetchWord()
            IP := targetIp
        CASE 0xEB
            VAR displacement := SignedByte(FetchByte())
            IP += displacement
        CASE 0xEC
        CASE 0xED
        CASE 0xEE
        CASE 0xEF
            ExecutePort(opcode,DX)
        CASE 0xF4
            Halted := TRUE
        CASE 0xF5
            SetFlag(CarryFlag,!HasFlag(CarryFlag))
        CASE 0xF6
        CASE 0xF7
            ExecuteUnary(opcode)
        CASE 0xF8
            SetFlag(CarryFlag,FALSE)
        CASE 0xF9
            SetFlag(CarryFlag,TRUE)
        CASE 0xFA
            SetFlag(InterruptFlag,FALSE)
        CASE 0xFB
            SetFlag(InterruptFlag,TRUE)
        CASE 0xFC
            SetFlag(DirectionFlag,FALSE)
        CASE 0xFD
            SetFlag(DirectionFlag,TRUE)
        CASE 0xFE
        CASE 0xFF
            ExecuteIndirect(opcode)
        OTHERWISE
            Fault("Unsupported 8086 opcode "+opcode:ToString("X2"))
        END SWITCH
    END METHOD

    PRIVATE METHOD FetchImmediate(wide AS LOGIC) AS INT
        IF wide
            RETURN FetchWord()
        ENDIF
        RETURN FetchByte()
    END METHOD

    PRIVATE METHOD ExecuteArithmetic(opcode AS INT) AS VOID
        VAR operation := (opcode >> 3) & 7
        VAR form := opcode & 7
        VAR wide := (opcode & 1) != 0
        IF form >= 4
            VAR immediate := FetchImmediate(wide)
            VAR result := Arithmetic(operation,ReadRegister(0,wide),immediate,wide)
            IF operation != 7
                WriteRegister(0,wide,result)
            ENDIF
            RETURN
        ENDIF
        VAR operand := DecodeOperand(OUT VAR index)
        VAR registerValue := ReadRegister(index,wide)
        VAR operandValue := ReadOperand(operand,wide)
        IF (form & 2) != 0
            VAR result := Arithmetic(operation,registerValue,operandValue,wide)
            IF operation != 7
                WriteRegister(index,wide,result)
            ENDIF
        ELSE
            VAR result := Arithmetic(operation,operandValue,registerValue,wide)
            IF operation != 7
                WriteOperand(operand,wide,result)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteImmediateArithmetic(opcode AS INT) AS VOID
        VAR wide := (opcode & 1) != 0
        VAR operand := DecodeOperand(OUT VAR operation)
        LOCAL immediate AS INT
        IF opcode == 0x83
            immediate := SignedByte(FetchByte()) & 0xFFFF
        ELSE
            immediate := FetchImmediate(wide)
        ENDIF
        VAR result := Arithmetic(operation,ReadOperand(operand,wide),immediate,wide)
        IF operation != 7
            WriteOperand(operand,wide,result)
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteMove(opcode AS INT) AS VOID
        VAR wide := (opcode & 1) != 0
        VAR operand := DecodeOperand(OUT VAR index)
        IF (opcode & 2) != 0
            WriteRegister(index,wide,ReadOperand(operand,wide))
        ELSE
            WriteOperand(operand,wide,ReadRegister(index,wide))
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteSegmentMove(opcode AS INT) AS VOID
        VAR operand := DecodeOperand(OUT VAR index)
        IF index > 3
            Fault("Unsupported segment register encoding")
        ENDIF
        IF opcode == 0x8C
            WriteOperand(operand,TRUE,ReadSegment(index))
        ELSE
            WriteSegment(index,ReadOperand(operand,TRUE))
            _inhibitTrap := index == 2
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteDirectMove(opcode AS INT) AS VOID
        VAR wide := (opcode & 1) != 0
        VAR address := FetchWord()
        VAR segmentValue := SegmentFor(3)
        IF (opcode & 2) != 0
            IF wide
                WriteWord(segmentValue,address,AX)
            ELSE
                WriteByte(segmentValue,address,AL)
            ENDIF
        ELSEIF wide
            AX := ReadWord(segmentValue,address)
        ELSE
            AL := ReadByte(segmentValue,address)
        ENDIF
    END METHOD

    PRIVATE METHOD Condition(conditionCode AS INT) AS LOGIC
        LOCAL result AS LOGIC
        SWITCH conditionCode >> 1
        CASE 0
            result := HasFlag(OverflowFlag)
        CASE 1
            result := HasFlag(CarryFlag)
        CASE 2
            result := HasFlag(ZeroFlag)
        CASE 3
            result := HasFlag(CarryFlag | ZeroFlag)
        CASE 4
            result := HasFlag(SignFlag)
        CASE 5
            result := HasFlag(ParityFlag)
        CASE 6
            result := HasFlag(SignFlag) != HasFlag(OverflowFlag)
        OTHERWISE
            result := HasFlag(ZeroFlag) .OR. HasFlag(SignFlag) != HasFlag(OverflowFlag)
        END SWITCH
        RETURN IIF((conditionCode & 1) == 0,result,!result)
    END METHOD

    PRIVATE METHOD ExecuteLoop(opcode AS INT) AS VOID
        VAR displacement := SignedByte(FetchByte())
        IF opcode == 0xE3
            IF CX == 0
                IP += displacement
            ENDIF
            RETURN
        ENDIF
        CX--
        IF CX != 0 .AND. (opcode == 0xE2 .OR. HasFlag(ZeroFlag) == (opcode == 0xE1))
            IP += displacement
        ENDIF
    END METHOD

    PRIVATE METHOD ExecutePort(opcode AS INT, port AS INT) AS VOID
        VAR wide := (opcode & 1) != 0
        IF (opcode & 2) == 0
            AL := _bus:ReadPort(port)
            IF wide
                AH := _bus:ReadPort((port+1) & 0xFFFF)
            ENDIF
        ELSE
            _bus:WritePort(port,(BYTE)AL)
            IF wide
                _bus:WritePort((port+1) & 0xFFFF,(BYTE)AH)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD ExecuteUnary(opcode AS INT) AS VOID
        VAR wide := (opcode & 1) != 0
        VAR operand := DecodeOperand(OUT VAR operation)
        IF operation <= 1
            VAR immediate := FetchImmediate(wide)
            LogicalValue(ReadOperand(operand,wide) & immediate,wide)
            RETURN
        ENDIF
        VAR operandValue := ReadOperand(operand,wide)
        SWITCH operation
        CASE 2
            WriteOperand(operand,wide,(~operandValue) & OperandMask(wide))
        CASE 3
            WriteOperand(operand,wide,SubtractValue(0,operandValue,0,wide))
        CASE 4
        CASE 5
            Multiply(operandValue,operation == 5,wide)
        CASE 6
        CASE 7
            Divide(operandValue,operation == 7,wide)
        END SWITCH
    END METHOD

    PRIVATE METHOD ExecuteIndirect(opcode AS INT) AS VOID
        VAR wide := opcode == 0xFF
        VAR operand := DecodeOperand(OUT VAR operation)
        IF operation <= 1
            WriteOperand(operand,wide,Increment(ReadOperand(operand,wide),operation == 1,wide))
            RETURN
        ENDIF
        IF !wide
            Fault("Unsupported byte group encoding")
        ENDIF
        SWITCH operation
        CASE 2
            VAR targetIp := ReadOperand(operand,TRUE)
            Push(IP)
            IP := targetIp
        CASE 3
        CASE 5
            ReadFarPointer(operand,OUT VAR targetIp,OUT VAR targetCs)
            IF operation == 3
                Push(CS)
                Push(IP)
            ENDIF
            CS := targetCs
            IP := targetIp
        CASE 4
            IP := ReadOperand(operand,TRUE)
        CASE 6
        CASE 7
            VAR operandValue := ReadOperand(operand,TRUE)
            IF operand:IsRegister .AND. operand:RegisterIndex == 4
                operandValue -= 2
            ENDIF
            Push(operandValue)
        OTHERWISE
            Fault("Unsupported word group encoding")
        END SWITCH
    END METHOD

    PRIVATE METHOD ExecuteString(opcode AS INT, budget AS Basic8086ExecutionBudget?, singleStep AS LOGIC) AS VOID
        VAR wide := (opcode & 1) != 0
        VAR repeating := _repeatPrefix != 0
        IF repeating .AND. CX == 0
            RETURN
        ENDIF
        VAR increment := IIF(wide,2,1)*IIF(HasFlag(DirectionFlag),-1,1)
        // Segment selection, width, direction and operation are constant
        // throughout the instruction. Commit each element's indices before
        // the next checkpoint, preserving overlap and device byte ordering.
        SWITCH opcode & 0xFE
        CASE 0xA4
            VAR sourceSegment := SegmentFor(3)
            VAR destinationSegment := ES
            DO WHILE TRUE
                VAR element := ReadStringElement(sourceSegment,SI,wide)
                WriteStringElement(destinationSegment,DI,wide,element)
                SI += increment
                DI += increment
                IF !ContinueString(repeating,FALSE,budget,singleStep)
                    EXIT
                ENDIF
            ENDDO
        CASE 0xA6
            VAR sourceSegment := SegmentFor(3)
            VAR destinationSegment := ES
            DO WHILE TRUE
                VAR sourceValue := ReadStringElement(sourceSegment,SI,wide)
                VAR destinationValue := ReadStringElement(destinationSegment,DI,wide)
                SubtractValue(sourceValue,destinationValue,0,wide)
                SI += increment
                DI += increment
                IF !ContinueString(repeating,TRUE,budget,singleStep)
                    EXIT
                ENDIF
            ENDDO
        CASE 0xAA
            VAR destinationSegment := ES
            VAR element := ReadRegister(0,wide)
            DO WHILE TRUE
                WriteStringElement(destinationSegment,DI,wide,element)
                DI += increment
                IF !ContinueString(repeating,FALSE,budget,singleStep)
                    EXIT
                ENDIF
            ENDDO
        CASE 0xAC
            VAR sourceSegment := SegmentFor(3)
            DO WHILE TRUE
                WriteRegister(0,wide,ReadStringElement(sourceSegment,SI,wide))
                SI += increment
                IF !ContinueString(repeating,FALSE,budget,singleStep)
                    EXIT
                ENDIF
            ENDDO
        CASE 0xAE
            VAR destinationSegment := ES
            VAR element := ReadRegister(0,wide)
            DO WHILE TRUE
                SubtractValue(element,ReadStringElement(destinationSegment,DI,wide),0,wide)
                DI += increment
                IF !ContinueString(repeating,TRUE,budget,singleStep)
                    EXIT
                ENDIF
            ENDDO
        END SWITCH
    END METHOD

    [MethodImpl(MethodImplOptions.AggressiveInlining)];
    PRIVATE METHOD ContinueString(repeating AS LOGIC, comparing AS LOGIC, budget AS Basic8086ExecutionBudget?, singleStep AS LOGIC) AS LOGIC
        IF !repeating
            RETURN FALSE
        ENDIF
        CX--
        IF CX == 0 .OR. (comparing .AND. HasFlag(ZeroFlag) != (_repeatPrefix == 0xF3))
            RETURN FALSE
        ENDIF
        IF singleStep
            // IRET from the trap can resume the remaining iterations.
            IP := _instructionIp
            RETURN FALSE
        ENDIF
        budget?:Advance(SELF)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD ReadStringElement(segmentValue AS INT, offsetValue AS INT, wide AS LOGIC) AS INT
        IF wide
            RETURN ReadWord(segmentValue,offsetValue)
        ENDIF
        RETURN ReadByte(segmentValue,offsetValue)
    END METHOD

    PRIVATE METHOD WriteStringElement(segmentValue AS INT, offsetValue AS INT, wide AS LOGIC, element AS INT) AS VOID
        IF wide
            WriteWord(segmentValue,offsetValue,element)
        ELSE
            WriteByte(segmentValue,offsetValue,element)
        ENDIF
    END METHOD

END CLASS
