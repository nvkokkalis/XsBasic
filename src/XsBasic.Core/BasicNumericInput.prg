USING System
USING System.Numerics
NAMESPACE XsBasic.Core

// FIN/FIDIG/FINE: accumulate digits, promote at the integer and seven-
// digit boundaries, then scale using the original MBF double powers of ten.
INTERNAL STATIC CLASS BasicNumericInput
    PRIVATE STATIC INITONLY _powers := CreatePowers() AS BasicMbf[]

    PRIVATE STATIC METHOD CreatePowers() AS BasicMbf[]
        // MATH1 $DP00 through 10^38, in stored low-byte-first order.
        VAR encoded := <STRING>{;
        "0000000000000081",;
        "0000000000002084",;
        "0000000000004887",;
        "0000000000007A8A",;
        "0000000000401C8E",;
        "0000000000504391",;
        "0000000000247494",;
        "0000000080961898",;
        "0000000020BC3E9B",;
        "00000000286B6E9E",;
        "00000000F90215A2",;
        "00000040B7433AA5",;
        "00000010A5D468A8",;
        "0000002AE78411AC",;
        "000080F420E635AF",;
        "0000A031A95F63B2",;
        "000004BFC91B0EB6",;
        "0000C52EBCA231B9",;
        "0040763A6B0B5EBC",;
        "00E8890423C70AC0",;
        "0062ACC5EB782DC3",;
        "807A17B726D758C6",;
        "90AC6E32788607CA",;
        "B4570A3F166829CD",;
        "A1EDCCCE1BC253D0",;
        "85144061515904D4",;
        "A61990B9A56F25D7",;
        "0F20F4278FCB4EDA",;
        "0A94F878393F01DE",;
        "0CB936D7078F21E1",;
        "4F6704CDC9F249E4",;
        "238145407C6F7CE7",;
        "B6702BA8ADC51DEB",;
        "E34C3612193745EE",;
        "1CE0C356DF8476F1",;
        "116C3A960B131AF5",;
        "1607C97BCE9740F8",;
        "DB48BB1AC2BD70FB",;
        "890DB550997616FF"}
        VAR result := BasicMbf[]{encoded:Length}
        FOR VAR index := 0 UPTO encoded:Length-1
            result[index] := BasicMbf.FromBytes(Convert.FromHexString(encoded[index]))
        NEXT
        RETURN result
    END METHOD

    INTERNAL STATIC METHOD PowerOfTen(power AS INT) AS BasicMbf
        RETURN _powers[power]
    END METHOD

    INTERNAL STATIC METHOD Parse(text AS STRING, forceDouble AS LOGIC, context AS BasicNumericContext?) AS BasicValue
        VAR spelling := BasicLexer.WithoutNumberSpaces(text):ToUpperInvariant()
        IF spelling:StartsWith("&")
            RETURN ParseRadix(spelling)
        ENDIF
        context?:BeginLimitedWarnings()
        TRY
            RETURN ParseDecimal(spelling,forceDouble,context)
        FINALLY
            context?:EndLimitedWarnings()
        END TRY
    END METHOD

    PRIVATE STATIC METHOD ParseRadix(spelling AS STRING) AS BasicValue
        VAR radix := IIF(spelling:StartsWith("&H"),16,8)
        VAR start := IIF(spelling:StartsWith("&H") .OR. spelling:StartsWith("&O"),2,1)
        VAR magnitude := 0
        FOR VAR index := start UPTO spelling:Length-1
            VAR digit := "0123456789ABCDEF":IndexOf(spelling[index])
            IF digit < 0 .OR. digit >= radix
                THROW BasicRuntimeException{2}
            ENDIF
            magnitude := magnitude*radix+digit
            // OCTCNS accepts at most four hexadecimal digits, including zeroes.
            IF magnitude > 65535 .OR. (radix == 16 .AND. index-start >= 4)
                THROW BasicRuntimeException{6}
            ENDIF
        NEXT
        RETURN BasicValue{BasicValueBytes.SignedWord(magnitude),'%'}
    END METHOD

    PRIVATE STATIC METHOD ParseDecimal(spelling AS STRING, forceDouble AS LOGIC, context AS BasicNumericContext?) AS BasicValue
        VAR position := 0
        VAR negative := spelling:StartsWith('-')
        IF negative .OR. spelling:StartsWith('+')
            position++
        ENDIF
        VAR significant := 0
        VAR decimals := 0
        VAR decimalPoint := FALSE
        VAR magnitude := BasicMbf.FromDouble(0,56)
        VAR ten := PowerOfTen(1)
        DO WHILE position < spelling:Length
            VAR character := spelling[position]
            IF character >= '0' .AND. character <= '9'
                VAR digit := (INT)character-(INT)'0'
                IF significant != 0 .OR. digit != 0
                    significant++
                ENDIF
                IF decimalPoint
                    decimals++
                ENDIF
                magnitude := magnitude:Multiply(ten,context):Add(BasicMbf.FromDouble(digit,56),context)
            ELSEIF character == '.' .AND. !decimalPoint
                decimalPoint := TRUE
            ELSE
                EXIT
            ENDIF
            position++
        ENDDO
        VAR precision := IIF(forceDouble .OR. significant > 7,56,24)
        VAR floating := forceDouble .OR. decimalPoint .OR. significant > 5 .OR. magnitude:AsDouble() > IIF(negative,32768,32767)
        VAR exponent := -decimals
        IF position < spelling:Length
            VAR marker := spelling[position]
            position++
            SWITCH marker
            CASE 'D'
            CASE 'E'
                floating := TRUE
                IF marker == 'D'
                    precision := 56
                ENDIF
                exponent += ReadExponent(spelling,REF position)
            CASE '#'
                floating := TRUE
                precision := 56
            CASE '!'
                floating := TRUE
                precision := 24
                // FINS forces the accumulated significand before FINE.
                magnitude := magnitude:ConvertPrecision(24,context):ConvertPrecision(56,context)
            CASE '%'
                // FIN consumes % without forcing integer precision.
                floating := floating .OR. precision == 56
            OTHERWISE
                THROW BasicRuntimeException{2}
            END SWITCH
        ENDIF
        IF position != spelling:Length
            THROW BasicRuntimeException{2}
        ENDIF
        IF !floating
            RETURN BasicValue{magnitude:AsDouble()*IIF(negative,-1,1),'%'}
        ENDIF
        IF !magnitude:Mantissa.IsZero
            IF exponent > 38
                magnitude := BasicMbf.Fault(6,1,precision,context):ConvertPrecision(56,context)
            ELSEIF exponent < -76
                magnitude := BasicMbf.FromDouble(0,56)
            ELSEIF exponent < -38
                magnitude := magnitude:Divide(PowerOfTen(-exponent-38),context):Divide(PowerOfTen(38),context)
            ELSEIF exponent < 0
                magnitude := magnitude:Divide(PowerOfTen(-exponent),context)
            ELSEIF exponent > 0
                magnitude := magnitude:Multiply(PowerOfTen(exponent),context)
            ENDIF
        ENDIF
        magnitude := magnitude:ConvertPrecision(precision,context)
        RETURN BasicValue{IIF(negative,magnitude:Negate(),magnitude)}
    END METHOD

    PRIVATE STATIC METHOD ReadExponent(spelling AS STRING, position REF INT) AS INT
        VAR negative := FALSE
        IF position < spelling:Length .AND. (spelling[position] == '+' .OR. spelling[position] == '-')
            negative := spelling[position] == '-'
            position++
        ENDIF
        VAR magnitude := 0
        DO WHILE position < spelling:Length .AND. spelling[position] >= '0' .AND. spelling[position] <= '9'
            magnitude := Math.Min(32767,magnitude*10+(INT)spelling[position]-(INT)'0')
            position++
        ENDDO
        RETURN IIF(negative,-magnitude,magnitude)
    END METHOD
END CLASS
