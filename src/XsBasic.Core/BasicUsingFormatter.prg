USING System
USING System.Globalization
USING System.Numerics
USING System.Text
NAMESPACE XsBasic.Core

// BIPRTU PRINUS scans fields as expressions are evaluated. Literal text
// before a failing field is already output, and a format can be reused.
INTERNAL STATIC CLASS BasicUsingFormatter
    PUBLIC STATIC METHOD Print(parser AS BasicParser, device AS IBasicOutputDevice) AS VOID
        VAR format := parser:Expression(1):StringValue()
        parser:Require(";")
        IF format:Length == 0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR position := 0
        VAR usedField := FALSE
        DO WHILE TRUE
            VAR field := NextField(format,REF position,device)
            IF field == NULL
                IF !usedField
                    THROW BasicRuntimeException{5}
                ENDIF
                position := 0
                usedField := FALSE
                LOOP
            ENDIF
            VAR value := parser:Expression(1)
            device:WriteText(field:Render(value))
            parser:ReleaseTemporary(value)
            usedField := TRUE
            VAR separated := parser:Match(";") .OR. parser:Match(",")
            IF parser:AtStatementEnd()
                // Print trailing literals, stopping at the first unused field.
                NextField(format,REF position,device)
                IF !separated
                    device:NewLine()
                ENDIF
                RETURN
            ENDIF
            IF !separated
                THROW BasicRuntimeException{2}
            ENDIF
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD NextField(format AS STRING, position REF INT, device AS IBasicOutputDevice) AS BasicUsingField?
        VAR literal := StringBuilder{}
        DO WHILE position < format:Length
            IF format[position] == '_' .AND. position+1 < format:Length
                literal:Append(format[position+1])
                position += 2
                LOOP
            ENDIF
            VAR field := BasicUsingField.TryRead(format,REF position)
            IF field != NULL
                IF literal:Length > 0
                    device:WriteText(literal:ToString())
                ENDIF
                RETURN field
            ENDIF
            literal:Append(format[position])
            position++
        ENDDO
        IF literal:Length > 0
            device:WriteText(literal:ToString())
        ENDIF
        RETURN NULL
    END METHOD
END CLASS

INTERNAL SEALED CLASS BasicUsingField
    PRIVATE _stringWidth := -1 AS INT
    PRIVATE _width AS INT
    PRIVATE _leftWidth AS INT
    PRIVATE _fractionDigits AS INT
    PRIVATE _decimalPoint AS LOGIC
    PRIVATE _hasDigit AS LOGIC
    PRIVATE _leadingPlus AS LOGIC
    PRIVATE _trailingSign AS CHAR
    PRIVATE _stars AS LOGIC
    PRIVATE _currency AS LOGIC
    PRIVATE _grouping AS LOGIC
    PRIVATE _scientific AS LOGIC

    PRIVATE CONSTRUCTOR()
    END CONSTRUCTOR

    PUBLIC STATIC METHOD TryRead(format AS STRING, position REF INT) AS BasicUsingField?
        VAR field := BasicUsingField{}
        SWITCH format[position]
        CASE '!'
            field:_stringWidth := 1
            position++
            RETURN field
        CASE '&'
            field:_stringWidth := 0
            position++
            RETURN field
        CASE (CHAR)92 // Fixed-width string field: backslash, spaces, backslash.
            VAR finish := position+1
            DO WHILE finish < format:Length .AND. format[finish] == ' '
                finish++
            ENDDO
            IF finish < format:Length .AND. format[finish] == (CHAR)92
                field:_stringWidth := finish-position+1
                position := finish+1
                RETURN field
            ENDIF
            RETURN NULL
        END SWITCH
        VAR start := position
        VAR cursor := start
        IF format[cursor] == '+'
            field:_leadingPlus := TRUE
            cursor++
        ENDIF
        IF HasPair(format,cursor,'*')
            field:_stars := TRUE
            cursor += 2
            IF cursor < format:Length .AND. format[cursor] == '$'
                field:_currency := TRUE
                cursor++
            ENDIF
        ELSEIF HasPair(format,cursor,'$')
            field:_currency := TRUE
            cursor += 2
        ENDIF
        VAR prefix := field:_stars .OR. field:_currency
        IF cursor >= format:Length .OR. (format[cursor] != '#' .AND. !prefix .AND. !StartsFraction(format,cursor))
            IF !prefix
                RETURN NULL
            ENDIF
        ENDIF
        DO WHILE cursor < format:Length .AND. (format[cursor] == '#' .OR. format[cursor] == ',')
            field:_hasDigit := field:_hasDigit .OR. format[cursor] == '#'
            field:_grouping := field:_grouping .OR. format[cursor] == ','
            cursor++
        ENDDO
        field:_leftWidth := cursor-start
        IF cursor < format:Length .AND. format[cursor] == '.'
            field:_decimalPoint := TRUE
            cursor++
            DO WHILE cursor < format:Length .AND. format[cursor] == '#'
                field:_fractionDigits++
                field:_hasDigit := TRUE
                cursor++
            ENDDO
        ENDIF
        IF cursor+4 <= format:Length .AND. format:Substring(cursor,4) == "^^^^"
            field:_scientific := TRUE
            cursor += 4
        ENDIF
        IF !field:_leadingPlus .AND. cursor < format:Length .AND. (format[cursor] == '+' .OR. format[cursor] == '-')
            field:_trailingSign := format[cursor]
            cursor++
        ENDIF
        field:_width := cursor-start
        position := cursor
        RETURN field
    END METHOD

    PRIVATE STATIC METHOD HasPair(format AS STRING, position AS INT, character AS CHAR) AS LOGIC
        RETURN position+1 < format:Length .AND. format[position] == character .AND. format[position+1] == character
    END METHOD

    PRIVATE STATIC METHOD StartsFraction(format AS STRING, position AS INT) AS LOGIC
        RETURN position+1 < format:Length .AND. format[position] == '.' .AND. format[position+1] == '#'
    END METHOD

    PUBLIC METHOD Render(value AS BasicValue) AS STRING
        IF _stringWidth >= 0
            VAR stringValue := value:StringValue()
            IF _stringWidth == 0
                RETURN stringValue
            ENDIF
            RETURN stringValue:Substring(0,Math.Min(stringValue:Length,_stringWidth)):PadRight(_stringWidth)
        ENDIF
        IF !_hasDigit .OR. _leftWidth+_fractionDigits+IIF(_decimalPoint,1,0) > 24
            THROW BasicRuntimeException{5}
        ENDIF
        VAR number := value:AsMbf(IIF(value:Kind == '#',56,24))
        VAR negative := number:Mantissa.Sign < 0
        VAR sign := IIF(negative,"-",IIF(_leadingPlus,"+",""))
        LOCAL suffix := "" AS STRING
        IF _trailingSign != (CHAR)0
            suffix := IIF(negative,"-",IIF(_trailingSign == '+',"+"," "))
            sign := ""
        ENDIF
        VAR money := IIF(_currency,"$","")
        LOCAL magnitude AS STRING
        IF _scientific
            magnitude := ScientificText(number)
        ELSE
            magnitude := FixedText(number)
        ENDIF
        VAR contents := sign+money+magnitude+suffix
        // MATH1 PUFXE drops leading zeroes only when needed to fit the field.
        IF contents:Length > _width .AND. _fractionDigits > 0 .AND. magnitude:StartsWith("0.",StringComparison.Ordinal)
            magnitude := magnitude:Substring(1)
            contents := sign+money+magnitude+suffix
        ENDIF
        IF contents:Length > _width
            // The 3.23 integer floating-dollar overflow quirk documented
            // in the reference omits the leading negative sign in this range.
            IF _currency .AND. value:Kind == '%' .AND. value:Number <= -10000 .AND. value:Number >= -32767 .AND. _trailingSign == (CHAR)0
                contents := money+magnitude+suffix
            ENDIF
            RETURN "%"+contents
        ENDIF
        RETURN contents:PadLeft(_width,IIF(_stars,'*',' '))
    END METHOD

    PRIVATE METHOD FixedText(number AS BasicMbf) AS STRING
        VAR budget := IIF(number:Precision == 24,7,16)
        VAR places := Math.Min(_fractionDigits,budget-1-number:DecimalExponent())
        VAR magnitude := number:RoundedDecimalMagnitude(places)*BigInteger.Pow(10,_fractionDigits-places)
        RETURN DecimalText(magnitude,_grouping)
    END METHOD

    PRIVATE METHOD ScientificText(number AS BasicMbf) AS STRING
        VAR integerPlaces := Math.Max(0,_leftWidth-IIF(_trailingSign == (CHAR)0 .AND. _leftWidth > 0,1,0)-IIF(_currency,1,0))
        VAR exponent := IIF(number:Mantissa.IsZero,0,number:DecimalExponent()-integerPlaces+1)
        VAR budget := IIF(number:Precision == 24,7,16)
        VAR shift := _fractionDigits-exponent
        VAR places := Math.Min(shift,budget-1-number:DecimalExponent())
        VAR magnitude := number:RoundedDecimalMagnitude(places)*BigInteger.Pow(10,shift-places)
        IF !number:Mantissa.IsZero .AND. magnitude >= BigInteger.Pow(10,Math.Max(1,integerPlaces+_fractionDigits))
            magnitude /= 10
            exponent++
        ENDIF
        VAR contents := DecimalText(magnitude,FALSE)
        IF integerPlaces == 0 .AND. _fractionDigits > 0 .AND. contents:StartsWith("0.",StringComparison.Ordinal)
            contents := contents:Substring(1)
        ENDIF
        RETURN contents+IIF(number:Precision == 24,"E","D")+IIF(exponent < 0,"-","+")+Math.Abs(exponent):ToString("00",CultureInfo.InvariantCulture)
    END METHOD

    PRIVATE METHOD DecimalText(magnitude AS BigInteger, grouped AS LOGIC) AS STRING
        VAR digits := magnitude:ToString(CultureInfo.InvariantCulture):PadLeft(_fractionDigits+1,'0')
        VAR split := digits:Length-_fractionDigits
        VAR whole := digits:Substring(0,split)
        IF grouped
            VAR position := whole:Length-3
            DO WHILE position > 0
                whole := whole:Insert(position,",")
                position -= 3
            ENDDO
        ENDIF
        RETURN IIF(_decimalPoint,whole+"."+digits:Substring(split),whole)
    END METHOD
END CLASS
