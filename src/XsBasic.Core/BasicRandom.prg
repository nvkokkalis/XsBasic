USING System
USING System.Numerics
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicRandom
    // GWDATA.ASM RNDCOP: octal 122, 307, 117; MATH1.ASM RNDA/RNDC.
    PRIVATE CONST InitialSeed := 0x4FC752 AS INT
    PRIVATE _seed := InitialSeed AS INT

    PUBLIC METHOD Reset() AS VOID
        _seed := InitialSeed
    END METHOD

    PRIVATE METHOD Advance() AS VOID
        _seed := (INT)(((INT64)_seed*214013+2531011) & 0xFFFFFF)
    END METHOD

    PUBLIC METHOD NextValue(argument AS BasicValue) AS BasicValue
        RETURN NextValue(argument,NULL)
    END METHOD

    INTERNAL METHOD NextValue(argument AS BasicValue, context AS BasicNumericContext?) AS BasicValue
        VAR value := argument:AsMbf(24,context)
        VAR n := value:Mantissa.Sign
        IF n < 0
            VAR bytes := value:ToBytes()
            _seed := (INT)bytes[0] | ((INT)bytes[1] << 8) | ((INT)bytes[2] << 16)
        ENDIF
        IF n != 0
            Advance()
        ENDIF
        RETURN BasicValue{BasicMbf.FromRational(BigInteger{_seed},BigInteger.One,-24,24)}
    END METHOD

    PUBLIC METHOD Randomize(argument AS BasicValue) AS VOID
        IF argument:Kind == '$'
            THROW BasicRuntimeException{5}
        ENDIF
        LOCAL upper AS INT
        IF argument:Kind == '%'
            upper := BasicArithmetic.IntegerValue(argument) & 65535
        ELSE
            VAR bytes := argument:AsMbf(IIF(argument:Kind == '#',56,24)):ToBytes()
            VAR last := bytes:Length-1
            VAR highPair := (INT)bytes[last-1] | ((INT)bytes[last] << 8)
            VAR lowPair := (INT)bytes[last-3] | ((INT)bytes[last-2] << 8)
            upper := highPair ~ lowPair
        ENDIF
        // GWMAIN.ASM STRNDS writes the high word, retaining the low byte.
        _seed := (_seed & 255) | ((upper & 65535) << 8)
        Advance()
    END METHOD
END CLASS
