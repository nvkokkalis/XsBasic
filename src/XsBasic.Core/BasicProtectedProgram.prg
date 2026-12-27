USING System
NAMESPACE XsBasic.Core

// GIODSK PENCOD/PDECOD use descending indexes into the coefficient
// tables EXPCN and LOGP in MATH1. Disk protection is session state as
// well as a file representation, enforced by BasicProgram.
INTERNAL STATIC CLASS BasicProtectedProgram
    PRIVATE STATIC INITONLY _exp := <BYTE>{0x1E,0x1D,0xC4,0x77,0x26,0x97,0xE0,0x74,0x59,0x88,0x7C} AS BYTE[]
    PRIVATE STATIC INITONLY _log := <BYTE>{0xA9,0x84,0x8D,0xCD,0x75,0x83,0x43,0x63,0x24,0x83,0x19,0xF7,0x9A} AS BYTE[]

    INTERNAL STATIC METHOD Encode(binary AS BYTE[]) AS BYTE[]
        VAR result := BYTE[]{binary:Length+1}
        result[0] := 0xFE
        FOR VAR index := 1 UPTO binary:Length-1
            VAR first := (index-1)%_exp:Length
            VAR second := (index-1)%_log:Length
            VAR value := ((INT)binary[index]-(_log:Length-second)) & 255
            value := (value ~ _exp[first] ~ _log[second])+(_exp:Length-first)
            result[index] := (BYTE)(value & 255)
        NEXT
        result[result:Length-1] := 0x1A
        RETURN result
    END METHOD

    INTERNAL STATIC METHOD Decode(protectedBytes AS BYTE[]) AS BYTE[]
        VAR result := BYTE[]{protectedBytes:Length}
        result[0] := 0xFF
        FOR VAR index := 1 UPTO protectedBytes:Length-1
            VAR first := (index-1)%_exp:Length
            VAR second := (index-1)%_log:Length
            VAR value := ((INT)protectedBytes[index]-(_exp:Length-first)) & 255
            value := (value ~ _exp[first] ~ _log[second])+(_log:Length-second)
            result[index] := (BYTE)(value & 255)
        NEXT
        RETURN result
    END METHOD
END CLASS
