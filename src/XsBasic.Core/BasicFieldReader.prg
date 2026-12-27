USING System
NAMESPACE XsBasic.Core

// GWMAIN SCNVAL uses the destination type to choose STRLT2, FIN or
// FINDBL. DATA and console INPUT differ in their cursor/terminator rules.
INTERNAL STATIC CLASS BasicFieldReader
    INTERNAL STATIC METHOD Read(bytes AS BYTE[], start AS INT, boundary AS INT, kind AS CHAR, following OUT INT, contentAddress OUT INT) AS STRING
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
        RETURN BasicLexer.Slice(bytes,start,position)
    END METHOD

    INTERNAL STATIC METHOD Parse(raw AS STRING, kind AS CHAR, stringAddress AS INT, context AS BasicNumericContext?) AS BasicValue
        VAR spelling := raw:TrimStart(' ',(CHAR)9,(CHAR)10)
        IF kind == '$'
            IF spelling:StartsWith('"')
                VAR closing := spelling:IndexOf('"',1)
                IF closing < 0
                    RETURN BasicValue{spelling:Substring(1),stringAddress}
                ENDIF
                IF spelling:Substring(closing+1):Trim(' ',(CHAR)9,(CHAR)10):Length != 0
                    THROW BasicRuntimeException{2}
                ENDIF
                RETURN BasicValue{spelling:Substring(1,closing-1),stringAddress}
            ENDIF
            // STRLT2/LPTRLS suppress only trailing ASCII spaces in an
            // unquoted string. A missing closing quote retains its spaces.
            RETURN BasicValue{spelling:TrimEnd(' '),stringAddress}
        ENDIF
        RETURN NumericPrefix(spelling,kind == '#',FALSE,context)
    END METHOD

    INTERNAL STATIC METHOD Val(spelling AS STRING, context AS BasicNumericContext?) AS BasicValue
        IF spelling:Contains((CHAR)28) .OR. spelling:Contains((CHAR)29) .OR. spelling:Contains((CHAR)31)
            RETURN BasicValue{0,'#'}
        ENDIF
        IF spelling:Length == 0
            RETURN BasicValue{0,'%'}
        ENDIF
        RETURN NumericPrefix(spelling,TRUE,TRUE,context)
    END METHOD

    INTERNAL STATIC METHOD FileNumber(spelling AS STRING, kind AS CHAR, context AS BasicNumericContext?) AS BasicValue
        TRY
            RETURN NumericPrefix(spelling,kind == '#',TRUE,context)
        CATCH ex AS BasicRuntimeException WHEN ex:Code == 2
            RETURN BasicValue{0,kind}
        END TRY
    END METHOD

    PRIVATE STATIC METHOD NumericPrefix(spelling AS STRING, forceDouble AS LOGIC, prefixOnly AS LOGIC, context AS BasicNumericContext?) AS BasicValue
        VAR tokens := BasicLexer.Tokenize(spelling)
        VAR position := 0
        VAR sign := ""
        IF tokens:Count > 0 .AND. (tokens[0]:Text == "+" .OR. tokens[0]:Text == "-")
            sign := tokens[0]:Text
            position++
        ENDIF
        IF position >= tokens:Count .OR. tokens[position]:Kind != BasicTokenKind.NumberLiteral
            IF prefixOnly .OR. tokens:Count == 0
                RETURN BasicValue{0,IIF(forceDouble,'#','%')}
            ENDIF
            THROW BasicRuntimeException{2}
        ENDIF
        VAR literal := tokens[position]:Text
        IF !prefixOnly .AND. position+1 != tokens:Count
            THROW BasicRuntimeException{2}
        ENDIF
        IF literal:StartsWith('&')
            VAR value := BasicNumericInput.Parse(literal,FALSE,context)
            RETURN IIF(sign == "-",BasicArithmetic.Unary("-",value),value)
        ENDIF
        RETURN BasicNumericInput.Parse(sign+literal,forceDouble,context)
    END METHOD
END CLASS
