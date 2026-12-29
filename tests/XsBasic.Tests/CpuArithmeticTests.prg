USING System
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

// The exhaustive CPU tests and opt-in measurements occupy a worker for
// extended periods. Run them apart from timing-sensitive host I/O tests.
[CollectionDefinition("CPU verification",DisableParallelization := TRUE)];
PUBLIC SEALED CLASS CpuVerificationCollection
END CLASS

[Collection("CPU verification")];
PUBLIC CLASS CpuArithmeticTests
    [Fact];
    PUBLIC METHOD ByteShiftsAndRotatesMatchTheOriginalPerBitAlgorithm() AS VOID
        VAR operands := INT[]{256}
        FOR VAR index := 0 UPTO 255
            operands[index] := index
        NEXT
        CompareShifts(FALSE,operands)
    END METHOD

    [Fact];
    PUBLIC METHOD WordShiftsAndRotatesCoverEveryCountAndBoundaryOperand() AS VOID
        CompareShifts(TRUE,<INT>{0,1,2,7,8,15,16,0x7F,0x80,0xFF,0x100,0x101,0x1234,0x5555,0x7FFE,0x7FFF,;
            0x8000,0x8001,0xAAAA,0xA55A,0xFF00,0xFFFE,0xFFFF})
    END METHOD

    [Fact];
    PUBLIC METHOD ArithmeticUpdatesPreserveControlFlagsAndIncDecCarry() AS VOID
        VAR bus := FlatCpuTestBus{}
        VAR processor := Basic8086{bus}
        bus:WriteMemory(0,0x40) // INC AX.
        bus:WriteMemory(1,0x48) // DEC AX.
        bus:WriteMemory(2,0x31) // XOR AX,AX.
        bus:WriteMemory(3,0xC0)
        VAR control := 0xF002 | Basic8086.DirectionFlag | Basic8086.InterruptFlag
        processor:Flags := control | Basic8086.CarryFlag
        processor:AX := 0x7FFF
        processor:Step()
        Assert.Equal(0x8000,processor:AX)
        Assert.Equal(control | Basic8086.CarryFlag | Basic8086.OverflowFlag | Basic8086.AuxiliaryFlag | ;
            Basic8086.SignFlag | Basic8086.ParityFlag,processor:Flags)
        processor:Step()
        Assert.Equal(0x7FFF,processor:AX)
        Assert.Equal(control | Basic8086.CarryFlag | Basic8086.OverflowFlag | Basic8086.AuxiliaryFlag | ;
            Basic8086.ParityFlag,processor:Flags)
        processor:Step()
        Assert.Equal(0,processor:AX)
        Assert.Equal(control | Basic8086.ZeroFlag | Basic8086.ParityFlag,processor:Flags)
    END METHOD

    PRIVATE STATIC METHOD CompareShifts(wide AS LOGIC, operands AS INT[]) AS VOID
        VAR bus := FlatCpuTestBus{}
        VAR processor := Basic8086{bus}
        bus:WriteMemory(0,IIF(wide,(BYTE)0xD3,(BYTE)0xD2))
        FOR VAR operation := 0 UPTO 7
            bus:WriteMemory(1,(BYTE)(0xC0 | (operation << 3)))
            FOREACH operand AS INT IN operands
                FOR VAR count := 0 UPTO 255
                    FOR VAR carry := 0 UPTO 1
                        // Alternate the initial status flags, including
                        // those with undefined hardware results. Keep TF
                        // clear so a single instruction can be compared.
                        VAR initial := 0xF002 | Basic8086.DirectionFlag | Basic8086.InterruptFlag | carry
                        IF ((operand ~ count) & 1) != 0
                            initial := initial | Basic8086.OverflowFlag | Basic8086.SignFlag | Basic8086.ZeroFlag | ;
                                Basic8086.AuxiliaryFlag | Basic8086.ParityFlag
                        ENDIF
                        processor:IP := 0
                        processor:AX := IIF(wide,operand,0x5A00 | operand)
                        processor:CL := count
                        processor:Flags := initial
                        VAR expectedFlags := initial
                        VAR expected := ReferenceShift(operation,operand,count,wide,REF expectedFlags)
                        processor:Step()
                        VAR expectedAx := IIF(wide,expected,0x5A00 | expected)
                        IF processor:AX != expectedAx .OR. processor:Flags != expectedFlags .OR. processor:IP != 2
                            Assert.True(FALSE,String.Format("Width={0}, operation={1}, operand={2:X4}, CL={3}, initial CF={4}: AX={5:X4}/{6:X4}, flags={7:X4}/{8:X4}",;
                                <OBJECT>{IIF(wide,16,8),operation,operand,count,carry,processor:AX,expectedAx,processor:Flags,expectedFlags}))
                        ENDIF
                    NEXT
                NEXT
            NEXT
        NEXT
    END METHOD

    // Independent reference for the original interpreter's single-bit steps
    // and its modeled flag values, including undefined flags. The pinned
    // hardware suite separately verifies all architecturally defined flags.
    PRIVATE STATIC METHOD ReferenceShift(operation AS INT, operand AS INT, count AS INT, wide AS LOGIC, flags REF INT) AS INT
        IF count == 0
            RETURN operand
        ENDIF
        VAR mask := IIF(wide,65535,255)
        VAR sign := IIF(wide,32768,128)
        IF operation == 6
            flags := flags & ~(Basic8086.CarryFlag | Basic8086.OverflowFlag | Basic8086.AuxiliaryFlag)
            flags := ReferenceResultFlags(flags,mask,sign)
            RETURN mask
        ENDIF
        VAR result := operand
        VAR carry := (flags & Basic8086.CarryFlag) != 0
        FOR VAR index := 1 UPTO count
            LOCAL nextCarry AS LOGIC
            SWITCH operation
            CASE 0
                nextCarry := (result & sign) != 0
                result := ((result << 1) | IIF(nextCarry,1,0)) & mask
            CASE 1
                nextCarry := (result & 1) != 0
                result := (result >> 1) | IIF(nextCarry,sign,0)
            CASE 2
                nextCarry := (result & sign) != 0
                result := ((result << 1) | IIF(carry,1,0)) & mask
            CASE 3
                nextCarry := (result & 1) != 0
                result := (result >> 1) | IIF(carry,sign,0)
            CASE 4
                nextCarry := (result & sign) != 0
                result := (result << 1) & mask
            CASE 5
                nextCarry := (result & 1) != 0
                result := result >> 1
            OTHERWISE
                nextCarry := (result & 1) != 0
                result := (result >> 1) | (result & sign)
            END SWITCH
            carry := nextCarry
        NEXT
        flags := ReferenceFlag(flags,Basic8086.CarryFlag,carry)
        IF count == 1
            LOCAL overflow AS LOGIC
            SWITCH operation
            CASE 0
            CASE 2
            CASE 4
                overflow := ((result & sign) != 0) != carry
            CASE 1
            CASE 3
                overflow := ((result & sign) != 0) != ((result & (sign >> 1)) != 0)
            CASE 5
                overflow := (operand & sign) != 0
            OTHERWISE
                overflow := FALSE
            END SWITCH
            flags := ReferenceFlag(flags,Basic8086.OverflowFlag,overflow)
        ENDIF
        IF operation >= 4
            flags := ReferenceResultFlags(flags,result,sign)
        ENDIF
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD ReferenceResultFlags(flags AS INT, result AS INT, sign AS INT) AS INT
        VAR parity := 0
        FOR VAR bit := 0 UPTO 7
            parity := parity ~ ((result >> bit) & 1)
        NEXT
        flags := ReferenceFlag(flags,Basic8086.ParityFlag,parity == 0)
        flags := ReferenceFlag(flags,Basic8086.ZeroFlag,result == 0)
        RETURN ReferenceFlag(flags,Basic8086.SignFlag,(result & sign) != 0)
    END METHOD

    PRIVATE STATIC METHOD ReferenceFlag(flags AS INT, mask AS INT, enabled AS LOGIC) AS INT
        RETURN IIF(enabled,flags | mask,flags & ~mask)
    END METHOD
END CLASS
