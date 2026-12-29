USING System
USING System.Numerics
USING System.Runtime.CompilerServices
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS Basic8086
    PRIVATE CONST ResultFlagMask := ZeroFlag | SignFlag | ParityFlag AS INT
    PRIVATE CONST ArithmeticFlagMask := ResultFlagMask | CarryFlag | AuxiliaryFlag | OverflowFlag AS INT

    PRIVATE STATIC METHOD OperandMask(wide AS LOGIC) AS INT
        RETURN IIF(wide,0xFFFF,0xFF)
    END METHOD

    PRIVATE STATIC METHOD SignMask(wide AS LOGIC) AS INT
        RETURN IIF(wide,0x8000,0x80)
    END METHOD

    // The caller has already reduced the result to the operand width.
    [MethodImpl(MethodImplOptions.AggressiveInlining)];
    PRIVATE STATIC METHOD CalculateResultFlags(result AS INT, wide AS LOGIC) AS INT
        VAR sign := (result >> IIF(wide,8,0)) & SignFlag
        VAR parity := (1-(BitOperations.PopCount((DWORD)(result & 255)) & 1)) << 2
        RETURN sign | parity | IIF(result == 0,ZeroFlag,0)
    END METHOD

    PRIVATE METHOD ResultFlags(result AS INT, wide AS LOGIC) AS VOID
        _flags := (_flags & ~ResultFlagMask) | CalculateResultFlags(result,wide)
    END METHOD

    PRIVATE METHOD AddValue(left AS INT, right AS INT, carry AS INT, wide AS LOGIC) AS INT
        VAR mask := OperandMask(wide)
        VAR total := left+right+carry
        VAR result := total & mask
        VAR status := CalculateResultFlags(result,wide) | ((left ~ right ~ result) & AuxiliaryFlag)
        status := status | IIF(total > mask,CarryFlag,0)
        status := status | IIF((~(left ~ right) & (left ~ result) & SignMask(wide)) != 0,OverflowFlag,0)
        _flags := (_flags & ~ArithmeticFlagMask) | status
        RETURN result
    END METHOD

    PRIVATE METHOD SubtractValue(left AS INT, right AS INT, borrow AS INT, wide AS LOGIC) AS INT
        VAR total := left-right-borrow
        VAR result := total & OperandMask(wide)
        VAR status := CalculateResultFlags(result,wide) | ((left ~ right ~ result) & AuxiliaryFlag)
        status := status | IIF(total < 0,CarryFlag,0)
        status := status | IIF(((left ~ right) & (left ~ result) & SignMask(wide)) != 0,OverflowFlag,0)
        _flags := (_flags & ~ArithmeticFlagMask) | status
        RETURN result
    END METHOD

    PRIVATE METHOD LogicalValue(result AS INT, wide AS LOGIC) AS INT
        result := result & OperandMask(wide)
        _flags := (_flags & ~ArithmeticFlagMask) | CalculateResultFlags(result,wide)
        RETURN result
    END METHOD

    PRIVATE METHOD Arithmetic(operation AS INT, left AS INT, right AS INT, wide AS LOGIC) AS INT
        SWITCH operation
        CASE 0
            RETURN AddValue(left,right,0,wide)
        CASE 1
            RETURN LogicalValue(left | right,wide)
        CASE 2
            RETURN AddValue(left,right,IIF(HasFlag(CarryFlag),1,0),wide)
        CASE 3
            RETURN SubtractValue(left,right,IIF(HasFlag(CarryFlag),1,0),wide)
        CASE 4
            RETURN LogicalValue(left & right,wide)
        CASE 5
        CASE 7
            RETURN SubtractValue(left,right,0,wide)
        CASE 6
            RETURN LogicalValue(left ~ right,wide)
        END SWITCH
        THROW ArgumentOutOfRangeException{nameof(operation)}
    END METHOD

    PRIVATE METHOD Increment(operandValue AS INT, decrement AS LOGIC, wide AS LOGIC) AS INT
        VAR result := (operandValue+IIF(decrement,-1,1)) & OperandMask(wide)
        VAR overflow := IIF(decrement,operandValue == SignMask(wide),result == SignMask(wide))
        VAR status := CalculateResultFlags(result,wide) | ((operandValue ~ result) & AuxiliaryFlag)
        status := status | IIF(overflow,OverflowFlag,0)
        // INC and DEC update the other arithmetic flags while retaining CF.
        _flags := (_flags & ~(ArithmeticFlagMask & ~CarryFlag)) | status
        RETURN result
    END METHOD

    PRIVATE METHOD AdjustDecimal(subtract AS LOGIC) AS VOID
        VAR original := AL
        VAR originalCarry := HasFlag(CarryFlag)
        VAR originalAuxiliary := HasFlag(AuxiliaryFlag)
        VAR adjustLow := (original & 15) > 9 .OR. originalAuxiliary
        VAR carry := FALSE
        IF adjustLow
            IF subtract
                AL := original-6
            ELSE
                AL := original+6
            ENDIF
        ENDIF
        SetFlag(AuxiliaryFlag,adjustLow)
        // The original ALU's decimal correction circuit treats an
        // already-set AF differently for the invalid 9Ah-9Fh inputs.
        IF original >= 0xA0 .OR. originalCarry .OR. (original > 0x99 .AND. !originalAuxiliary)
            AL += IIF(subtract,-0x60,0x60)
            carry := TRUE
        ENDIF
        SetFlag(CarryFlag,carry)
        ResultFlags(AL,FALSE)
    END METHOD

    PRIVATE METHOD AdjustAscii(subtract AS LOGIC) AS VOID
        VAR adjust := (AL & 15) > 9 .OR. HasFlag(AuxiliaryFlag)
        IF adjust
            // The original processor adjusts AL and AH separately.
            AL += IIF(subtract,-6,6)
            AH += IIF(subtract,-1,1)
        ENDIF
        AL := AL & 15
        SetFlag(AuxiliaryFlag,adjust)
        SetFlag(CarryFlag,adjust)
    END METHOD

    PRIVATE METHOD AdjustAfterMultiply(radix AS INT) AS VOID
        IF radix == 0
            ResultFlags(0,FALSE)
            Interrupt(0)
            RETURN
        ENDIF
        VAR original := AL
        AH := original/radix
        AL := original%radix
        ResultFlags(AL,FALSE)
    END METHOD

    PRIVATE METHOD AdjustBeforeDivide(radix AS INT) AS VOID
        AX := (AH*radix+AL) & 255
        ResultFlags(AL,FALSE)
    END METHOD

    PRIVATE METHOD Multiply(operandValue AS INT, signed AS LOGIC, wide AS LOGIC) AS VOID
        LOCAL product AS INT64
        LOCAL truncated AS LOGIC
        IF wide
            IF signed
                product := (INT64)SignedWord(AX)*SignedWord(operandValue)
            ELSE
                product := (INT64)AX*operandValue
            ENDIF
            IF _repeatPrefix != 0
                product := -product
            ENDIF
            truncated := IIF(signed,product < -32768 .OR. product > 32767,(product & 0xFFFF0000) != 0)
            AX := (INT)(product & 0xFFFF)
            DX := (INT)((product >> 16) & 0xFFFF)
        ELSE
            IF signed
                product := (INT64)SignedByte(AL)*SignedByte(operandValue)
            ELSE
                product := (INT64)AL*operandValue
            ENDIF
            IF _repeatPrefix != 0
                product := -product
            ENDIF
            truncated := IIF(signed,product < -128 .OR. product > 127,(product & 0xFF00) != 0)
            AX := (INT)(product & 0xFFFF)
        ENDIF
        SetFlag(CarryFlag,truncated)
        SetFlag(OverflowFlag,truncated)
    END METHOD

    PRIVATE METHOD Divide(operandValue AS INT, signed AS LOGIC, wide AS LOGIC) AS VOID
        LOCAL dividend AS INT64
        LOCAL divisor AS INT64
        IF wide
            dividend := ((INT64)DX << 16) | AX
            IF signed
                IF dividend >= (INT64)2147483648
                    dividend -= (INT64)4294967296
                ENDIF
                divisor := SignedWord(operandValue)
            ELSE
                divisor := operandValue
            ENDIF
        ELSE
            dividend := IIF(signed,SignedWord(AX),AX)
            divisor := IIF(signed,SignedByte(operandValue),operandValue)
        ENDIF
        IF divisor == 0
            Interrupt(0)
            RETURN
        ENDIF
        VAR quotient := dividend/divisor
        VAR remainder := dividend%divisor
        IF signed .AND. _repeatPrefix != 0
            quotient := -quotient
        ENDIF
        // The original IDIV accepts the symmetric signed range.
        VAR minimum := IIF(signed,1-SignMask(wide),0)
        VAR maximum := IIF(signed,SignMask(wide)-1,OperandMask(wide))
        IF quotient < minimum .OR. quotient > maximum
            Interrupt(0)
            RETURN
        ENDIF
        IF wide
            AX := (INT)quotient
            DX := (INT)remainder
        ELSE
            AL := (INT)quotient
            AH := (INT)remainder
        ENDIF
    END METHOD

    PRIVATE METHOD ShiftRotateOne(operation AS INT, operandValue AS INT, wide AS LOGIC) AS INT
        VAR mask := OperandMask(wide)
        VAR sign := SignMask(wide)
        LOCAL result AS INT
        LOCAL carry AS LOGIC
        LOCAL overflow AS LOGIC
        // The fixed-count opcodes and CL=1 need only a single bit step.
        // They also define OF, unlike larger counts in this processor model.
        SWITCH operation
        CASE 0 // ROL
            carry := (operandValue & sign) != 0
            result := ((operandValue << 1) | IIF(carry,1,0)) & mask
            overflow := ((result & sign) != 0) != carry
        CASE 1 // ROR
            carry := (operandValue & 1) != 0
            result := (operandValue >> 1) | IIF(carry,sign,0)
            overflow := ((result & sign) != 0) != ((result & (sign >> 1)) != 0)
        CASE 2 // RCL
            carry := (operandValue & sign) != 0
            result := ((operandValue << 1) | (_flags & CarryFlag)) & mask
            overflow := ((result & sign) != 0) != carry
        CASE 3 // RCR
            carry := (operandValue & 1) != 0
            result := (operandValue >> 1) | IIF(HasFlag(CarryFlag),sign,0)
            overflow := ((result & sign) != 0) != ((result & (sign >> 1)) != 0)
        CASE 4 // SHL/SAL
            carry := (operandValue & sign) != 0
            result := (operandValue << 1) & mask
            overflow := ((result & sign) != 0) != carry
        CASE 5 // SHR
            carry := (operandValue & 1) != 0
            result := operandValue >> 1
            overflow := (operandValue & sign) != 0
        CASE 6 // SETMO
            RETURN LogicalValue(mask,wide)
        OTHERWISE // SAR
            carry := (operandValue & 1) != 0
            result := (operandValue >> 1) | (operandValue & sign)
            overflow := FALSE
        END SWITCH
        VAR changedFlags := CarryFlag | OverflowFlag
        VAR status := IIF(carry,CarryFlag,0) | IIF(overflow,OverflowFlag,0)
        IF operation >= 4
            changedFlags := changedFlags | ResultFlagMask
            status := status | CalculateResultFlags(result,wide)
        ENDIF
        _flags := (_flags & ~changedFlags) | status
        RETURN result
    END METHOD

    // The decoder handles a zero count and the fixed single-bit operations.
    PRIVATE METHOD ShiftRotate(operation AS INT, operandValue AS INT, count AS INT, wide AS LOGIC) AS INT
        IF operation == 6
            // SETMO/SETMOC are aliases in the original group decoder.
            RETURN LogicalValue(OperandMask(wide),wide)
        ENDIF
        VAR width := IIF(wide,16,8)
        VAR mask := OperandMask(wide)
        VAR sign := SignMask(wide)
        LOCAL result AS INT
        LOCAL carry AS LOGIC
        // CL is an eight-bit count on the original processor. Rotates use
        // the appropriate ring length, while shifts saturate at the width.
        // A nonzero full rotation still updates CF. The existing model
        // preserves OF for these larger counts.
        SWITCH operation
        CASE 0 // ROL
            VAR rotation := count & (width-1)
            result := ((operandValue << rotation) | (operandValue >> (width-rotation))) & mask
            carry := (result & 1) != 0
        CASE 1 // ROR
            VAR rotation := count & (width-1)
            result := ((operandValue >> rotation) | (operandValue << (width-rotation))) & mask
            carry := (result & sign) != 0
        CASE 2 // RCL
        CASE 3 // RCR
            VAR ringWidth := width+1
            VAR rotation := IIF(wide,count%17,count%9)
            VAR extended := (operandValue << 1) | (_flags & CarryFlag)
            VAR ringMask := (mask << 1) | 1
            LOCAL rotated AS INT
            IF operation == 2
                rotated := ((extended << rotation) | (extended >> (ringWidth-rotation))) & ringMask
            ELSE
                rotated := ((extended >> rotation) | (extended << (ringWidth-rotation))) & ringMask
            ENDIF
            result := rotated >> 1
            carry := (rotated & 1) != 0
        CASE 4 // SHL/SAL
            IF count <= width
                carry := ((operandValue >> (width-count)) & 1) != 0
                result := (operandValue << count) & mask
            ELSE
                carry := FALSE
                result := 0
            ENDIF
        CASE 5 // SHR
            IF count <= width
                carry := ((operandValue >> (count-1)) & 1) != 0
                result := operandValue >> count
            ELSE
                carry := FALSE
                result := 0
            ENDIF
        OTHERWISE // SAR
            VAR shift := Math.Min(count,width)
            VAR extended := IIF((operandValue & sign) != 0,operandValue-(mask+1),operandValue)
            carry := ((operandValue >> (shift-1)) & 1) != 0
            result := (extended >> shift) & mask
        END SWITCH
        VAR changedFlags := CarryFlag
        VAR status := IIF(carry,CarryFlag,0)
        IF operation >= 4
            changedFlags := changedFlags | ResultFlagMask
            status := status | CalculateResultFlags(result,wide)
        ENDIF
        _flags := (_flags & ~changedFlags) | status
        RETURN result
    END METHOD
END CLASS
