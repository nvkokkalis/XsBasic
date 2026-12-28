USING System
NAMESPACE XsBasic.Core

// GWMAIN SCNVAL uses the destination type to choose STRLT2, FIN or
// FINDBL. DATA and console INPUT differ in their cursor/terminator rules.
INTERNAL STATIC CLASS BasicFieldReader
    INTERNAL STATIC METHOD Read(bytes AS BYTE[], start AS INT, boundary AS INT, kind AS CHAR, following OUT INT, contentAddress OUT INT, codePage := NULL AS BasicCodePage?) AS STRING
        VAR position := start
        DO WHILE position < boundary .AND. BasicLexer.IsSpace(bytes[position])
            position++
        ENDDO
        contentAddress := position
        IF kind == '$' .AND. position < boundary .AND. bytes[position] == 34
            position++
            contentAddress := position
            DO WHILE position < boundary .AND. bytes[position] != 34
                position++
            ENDDO
            IF position < boundary
                position++
            ENDIF
        ENDIF
        DO WHILE position < boundary .AND. bytes[position] != 44
            position++
        ENDDO
        following := position+1
        RETURN BasicLexer.Slice(bytes,start,position,codePage)
    END METHOD

    INTERNAL STATIC METHOD Parse(raw AS STRING, kind AS CHAR, stringAddress AS INT, context AS BasicNumericContext?, codePage := NULL AS BasicCodePage?) AS BasicValue
        VAR value := ParsePrefix(raw,kind,stringAddress,context,OUT VAR complete,codePage)
        IF !complete
            THROW BasicRuntimeException{2}
        ENDIF
        RETURN value
    END METHOD

    // SCNVAL/DOASIG convert and assign a READ value before STRDN2 checks
    // its terminator. Console INPUT examines both results before assigning.
    INTERNAL STATIC METHOD ParsePrefix(raw AS STRING, kind AS CHAR, stringAddress AS INT, context AS BasicNumericContext?, complete OUT LOGIC, codePage := NULL AS BasicCodePage?) AS BasicValue
        VAR spelling := raw:TrimStart(' ',(CHAR)9,(CHAR)10)
        IF kind == '$'
            complete := TRUE
            IF spelling:StartsWith('"')
                VAR closing := spelling:IndexOf('"',1)
                IF closing < 0
                    RETURN BasicValue{spelling:Substring(1),stringAddress}
                ENDIF
                complete := spelling:Substring(closing+1):Trim(' ',(CHAR)9,(CHAR)10):Length == 0
                RETURN BasicValue{spelling:Substring(1,closing-1),stringAddress}
            ENDIF
            // STRLT2/LPTRLS suppress only trailing ASCII spaces in an
            // unquoted string. A missing closing quote retains its spaces.
            RETURN BasicValue{spelling:TrimEnd(' '),stringAddress}
        ENDIF
        RETURN NumericPrefix(spelling,kind == '#',context,OUT complete,codePage)
    END METHOD

    INTERNAL STATIC METHOD Val(spelling AS STRING, context AS BasicNumericContext?, codePage := NULL AS BasicCodePage?) AS BasicValue
        IF spelling:Contains((CHAR)28) .OR. spelling:Contains((CHAR)29) .OR. spelling:Contains((CHAR)31)
            RETURN BasicValue{0,'#'}
        ENDIF
        IF spelling:Length == 0
            RETURN BasicValue{0,'%'}
        ENDIF
        RETURN NumericPrefix(spelling,TRUE,context,OUT NULL,codePage)
    END METHOD

    INTERNAL STATIC METHOD FileNumber(spelling AS STRING, kind AS CHAR, context AS BasicNumericContext?, codePage := NULL AS BasicCodePage?) AS BasicValue
        TRY
            RETURN NumericPrefix(spelling,kind == '#',context,OUT NULL,codePage)
        CATCH ex AS BasicRuntimeException WHEN ex:Code == 2
            RETURN BasicValue{0,kind}
        END TRY
    END METHOD

    PRIVATE STATIC METHOD NumericPrefix(spelling AS STRING, forceDouble AS LOGIC, context AS BasicNumericContext?, complete OUT LOGIC, codePage AS BasicCodePage?) AS BasicValue
        VAR tokens := BasicLexer.Tokenize(spelling,codePage)
        VAR position := 0
        VAR sign := ""
        IF tokens:Count > 0 .AND. (tokens[0]:Text == "+" .OR. tokens[0]:Text == "-")
            sign := tokens[0]:Text
            position++
        ENDIF
        IF position >= tokens:Count .OR. tokens[position]:Kind != BasicTokenKind.NumberLiteral
            complete := tokens:Count == 0
            RETURN BasicValue{0,IIF(forceDouble,'#','%')}
        ENDIF
        VAR literal := tokens[position]:Text
        complete := position+1 == tokens:Count
        IF literal:StartsWith('&')
            // MATH1 FN30 recognizes radix input before FN40 scans a sign.
            IF sign:Length != 0
                complete := FALSE
                RETURN BasicValue{0,IIF(forceDouble,'#','%')}
            ENDIF
            RETURN BasicNumericInput.Parse(literal,FALSE,context)
        ENDIF
        RETURN BasicNumericInput.Parse(sign+literal,forceDouble,context)
    END METHOD
END CLASS
