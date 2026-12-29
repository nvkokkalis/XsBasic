USING System
USING System.Numerics
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS Basic8086
    PRIVATE STATIC METHOD OperandMask(wide AS LOGIC) AS INT
        RETURN IIF(wide,0xFFFF,0xFF)
    END METHOD

    PRIVATE STATIC METHOD SignMask(wide AS LOGIC) AS INT
        RETURN IIF(wide,0x8000,0x80)
    END METHOD

    PRIVATE METHOD ResultFlags(result AS INT, wide AS LOGIC) AS VOID
        SetFlag(ZeroFlag,(result & OperandMask(wide)) == 0)
        SetFlag(SignFlag,(result & SignMask(wide)) != 0)
        SetFlag(ParityFlag,(BitOperations.PopCount((DWORD)(result & 255)) & 1) == 0)
    END METHOD

    PRIVATE METHOD AddValue(left AS INT, right AS INT, carry AS INT, wide AS LOGIC) AS INT
        VAR total := left+right+carry
        VAR result := total & OperandMask(wide)
        SetFlag(CarryFlag,total > OperandMask(wide))
        SetFlag(AuxiliaryFlag,((left ~ right ~ result) & 16) != 0)
        SetFlag(OverflowFlag,((~(left ~ right) & (left ~ result)) & SignMask(wide)) != 0)
        ResultFlags(result,wide)
        RETURN result
    END METHOD

    PRIVATE METHOD SubtractValue(left AS INT, right AS INT, borrow AS INT, wide AS LOGIC) AS INT
        VAR total := left-right-borrow
        VAR result := total & OperandMask(wide)
        SetFlag(CarryFlag,total < 0)
        SetFlag(AuxiliaryFlag,((left ~ right ~ result) & 16) != 0)
        SetFlag(OverflowFlag,(((left ~ right) & (left ~ result)) & SignMask(wide)) != 0)
        ResultFlags(result,wide)
        RETURN result
    END METHOD

    PRIVATE METHOD LogicalValue(result AS INT, wide AS LOGIC) AS INT
        result := result & OperandMask(wide)
        SetFlag(CarryFlag,FALSE)
        SetFlag(OverflowFlag,FALSE)
        SetFlag(AuxiliaryFlag,FALSE)
        ResultFlags(result,wide)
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
        VAR savedCarry := HasFlag(CarryFlag)
        LOCAL result AS INT
        IF decrement
            result := SubtractValue(operandValue,1,0,wide)
        ELSE
            result := AddValue(operandValue,1,0,wide)
        ENDIF
        SetFlag(CarryFlag,savedCarry)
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

    PRIVATE METHOD ShiftRotate(operation AS INT, operandValue AS INT, count AS INT, wide AS LOGIC) AS INT
        IF count == 0
            RETURN operandValue
        ENDIF
        IF operation == 6
            // SETMO/SETMOC are aliases in the original group decoder.
            RETURN LogicalValue(OperandMask(wide),wide)
        ENDIF
        VAR mask := OperandMask(wide)
        VAR sign := SignMask(wide)
        VAR originalSign := (operandValue & sign) != 0
        VAR result := operandValue
        VAR carry := HasFlag(CarryFlag)
        // The 8086 uses all eight bits of CL, unlike later processors.
        FOR VAR index := 1 UPTO count
            LOCAL nextCarry AS LOGIC
            SWITCH operation
            CASE 0 // ROL
                nextCarry := (result & sign) != 0
                result := ((result << 1) | IIF(nextCarry,1,0)) & mask
            CASE 1 // ROR
                nextCarry := (result & 1) != 0
                result := (result >> 1) | IIF(nextCarry,sign,0)
            CASE 2 // RCL
                nextCarry := (result & sign) != 0
                result := ((result << 1) | IIF(carry,1,0)) & mask
            CASE 3 // RCR
                nextCarry := (result & 1) != 0
                result := (result >> 1) | IIF(carry,sign,0)
            CASE 4 // SHL/SAL
                nextCarry := (result & sign) != 0
                result := (result << 1) & mask
            CASE 5 // SHR
                nextCarry := (result & 1) != 0
                result := result >> 1
            OTHERWISE // SAR
                nextCarry := (result & 1) != 0
                result := (result >> 1) | (result & sign)
            END SWITCH
            carry := nextCarry
        NEXT
        SetFlag(CarryFlag,carry)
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
                overflow := originalSign
            OTHERWISE
                overflow := FALSE
            END SWITCH
            SetFlag(OverflowFlag,overflow)
        ENDIF
        IF operation >= 4
            ResultFlags(result,wide)
        ENDIF
        RETURN result
    END METHOD
END CLASS
