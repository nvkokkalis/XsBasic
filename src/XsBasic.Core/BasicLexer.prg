USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// CRUNCH scans a byte buffer, retaining the source extent of each token.
// Stored reserved words are decoded from their byte codes; raw name bytes
// remain identifiers, regardless of their spelling.
PUBLIC STATIC CLASS BasicLexer
    INTERNAL CONST SourceLimit := 255 AS INT
    // OEM.H BUFLEN and GWMAIN KBFLEN/KRNSAV reserve three end bytes.
    // KRNSAV reports overflow when the remaining count reaches zero.
    INTERNAL CONST EncodedLimit := 314 AS INT

    PUBLIC STATIC METHOD Tokenize(source AS STRING, codePage := NULL AS BasicCodePage?) AS List<BasicToken>
        VAR page := codePage ?? BasicCodePage.Default
        VAR bytes := page:Encode(source)
        VAR result := List<BasicToken>{}
        LOCAL position := 0 AS INT
        LOCAL lineReference := FALSE AS LOGIC
        DO WHILE !SourceEnd(At(bytes,position))
            IF IsSpace(At(bytes,position))
                position++
                LOOP
            ENDIF
            VAR token := ReadToken(bytes,REF position,TRUE,lineReference,page)
            result:Add(token)
            IF token:Kind == BasicTokenKind.Keyword .OR. (token:Kind == BasicTokenKind.Operator .AND. IsLetter(At(bytes,token:Position)))
                lineReference := BasicKeywords.HasLineReference(token:Text)
            ELSEIF token:Kind == BasicTokenKind.Identifier .OR. token:Text == ":"
                lineReference := FALSE
            ENDIF
            IF token:Kind == BasicTokenKind.Keyword .AND. (token:Text == "REM" .OR. token:Text == "'")
                VAR start := position
                DO WHILE !SourceEnd(At(bytes,position))
                    position++
                ENDDO
                IF position > start
                    result:Add(BasicToken{BasicTokenKind.Comment,Slice(bytes,start,position,page),start,position-start})
                ENDIF
                EXIT
            ENDIF
            IF token:Kind == BasicTokenKind.Keyword .AND. token:Text == "DATA"
                VAR start := position
                position := DataEnd(bytes,position,TRUE)
                IF position > start
                    result:Add(BasicToken{BasicTokenKind.DataText,Slice(bytes,start,position,page),start,position-start})
                ENDIF
            ENDIF
        ENDDO
        RETURN result
    END METHOD

    INTERNAL STATIC METHOD At(bytes AS BYTE[], position AS INT) AS BYTE
        RETURN IIF(position < bytes:Length,bytes[position],(BYTE)0)
    END METHOD

    INTERNAL STATIC METHOD IsSpace(value AS BYTE) AS LOGIC
        RETURN value == 32 .OR. value == 9 .OR. value == 10
    END METHOD

    INTERNAL STATIC METHOD IsDigit(value AS BYTE) AS LOGIC
        RETURN value >= 48 .AND. value <= 57
    END METHOD

    PRIVATE STATIC METHOD IsLetter(value AS BYTE) AS LOGIC
        VAR upper := Upper(value)
        RETURN upper >= 65 .AND. upper <= 90
    END METHOD

    PRIVATE STATIC METHOD NameCharacter(value AS BYTE) AS LOGIC
        RETURN IsLetter(value) .OR. IsDigit(value) .OR. value == 46
    END METHOD

    PRIVATE STATIC METHOD Upper(value AS BYTE) AS BYTE
        RETURN IIF(value >= 97 .AND. value <= 122,(BYTE)(value-32),value)
    END METHOD

    INTERNAL STATIC METHOD SourceEnd(value AS BYTE) AS LOGIC
        RETURN value == 0 .OR. value == 13 .OR. value == 26
    END METHOD

    INTERNAL STATIC METHOD SkipSpace(bytes AS BYTE[], position AS INT) AS INT
        DO WHILE IsSpace(At(bytes,position))
            position++
        ENDDO
        RETURN position
    END METHOD

    INTERNAL STATIC METHOD Slice(bytes AS BYTE[], first AS INT, following AS INT, codePage := NULL AS BasicCodePage?) AS STRING
        VAR contents := BYTE[]{following-first}
        Array.Copy(bytes,first,contents,0,contents:Length)
        RETURN (codePage ?? BasicCodePage.Default):Decode(contents)
    END METHOD

    INTERNAL STATIC METHOD DataEnd(bytes AS BYTE[], position AS INT, sourceMode AS LOGIC) AS INT
        LOCAL quoted := FALSE AS LOGIC
        DO WHILE At(bytes,position) != 0 .AND. (!sourceMode .OR. !SourceEnd(At(bytes,position)))
            VAR value := At(bytes,position)
            IF value == 34
                quoted := !quoted
            ELSEIF value == 58 .AND. !quoted
                EXIT
            ENDIF
            position++
        ENDDO
        RETURN position
    END METHOD

    INTERNAL STATIC METHOD ReadToken(bytes AS BYTE[], position REF INT, sourceMode AS LOGIC, lineReference AS LOGIC, codePage := NULL AS BasicCodePage?) AS BasicToken
        VAR start := position
        VAR value := At(bytes,start)
        LOCAL kind := BasicTokenKind.Unknown AS BasicTokenKind
        LOCAL spelling AS STRING
        IF value == 34
            position++
            DO WHILE At(bytes,position) != 0 .AND. (!sourceMode .OR. !SourceEnd(At(bytes,position)))
                VAR current := At(bytes,position)
                position++
                IF current == 34
                    EXIT
                ENDIF
            ENDDO
            kind := BasicTokenKind.StringLiteral
            spelling := Slice(bytes,start,position,codePage)
        ELSEIF IsDigit(value) .OR. value == 46 .OR. value == 38
            position := NumberEnd(bytes,start,lineReference)
            kind := BasicTokenKind.NumberLiteral
            spelling := WithoutNumberSpaces(Slice(bytes,start,position,codePage)):ToUpperInvariant()
        ELSEIF IsLetter(value)
            position++
            DO WHILE NameCharacter(At(bytes,position))
                position++
            ENDDO
            VAR bare := Slice(bytes,start,position,codePage):ToUpperInvariant()
            IF sourceMode .AND. bare == "GO" .AND. IsSpace(At(bytes,position))
                VAR following := SkipSpace(bytes,position)
                // GWMAIN CHKRES recognizes the partial GO TO/GO SUB
                // spellings before the ordinary reserved-word boundary test.
                IF Matches(bytes,following,"TO")
                    position := following+2
                    RETURN BasicToken{BasicTokenKind.Keyword,"GOTO",start,position-start}
                ENDIF
                IF Matches(bytes,following,"SUB")
                    position := following+3
                    RETURN BasicToken{BasicTokenKind.Keyword,"GOSUB",start,position-start}
                ENDIF
            ENDIF
            IF sourceMode .AND. bare:Length > 2 .AND. bare:StartsWith("FN")
                position := start+2
                RETURN BasicToken{BasicTokenKind.Keyword,"FN",start,2}
            ELSEIF sourceMode .AND. bare:Length > 3 .AND. bare:StartsWith("USR")
                position := start+3
                RETURN BasicToken{BasicTokenKind.Keyword,"USR",start,3}
            ENDIF
            IF IsSuffix(At(bytes,position))
                position++
            ENDIF
            spelling := Slice(bytes,start,position,codePage):ToUpperInvariant()
            kind := BasicTokenKind.Identifier
            IF sourceMode
                IF IsWordOperator(spelling)
                    kind := BasicTokenKind.Operator
                ELSEIF bare == "TAB" .OR. bare == "SPC"
                    IF At(bytes,position) == 40 .AND. spelling == bare
                        kind := BasicTokenKind.Keyword
                    ENDIF
                ELSEIF BasicKeywords.Contains(spelling) .OR. BasicKeywords.Contains(bare)
                    kind := BasicTokenKind.Keyword
                ENDIF
            ENDIF
        ELSE
            position++
            spelling := Slice(bytes,start,position,codePage)
            IF sourceMode .AND. value == 63
                kind := BasicTokenKind.Keyword
                spelling := "PRINT"
            ELSEIF sourceMode .AND. value == 39
                kind := BasicTokenKind.Keyword
            ELSEIF "+-*/\^=<>":Contains(spelling)
                kind := BasicTokenKind.Operator
                IF value >= 60 .AND. value <= 62
                    VAR following := SkipSpace(bytes,position)
                    VAR second := At(bytes,following)
                    IF second >= 60 .AND. second <= 62 .AND. value != second
                        spelling += ((CHAR)second):ToString()
                        position := following+1
                    ENDIF
                ENDIF
            ELSEIF ":;,()[]#":Contains(spelling)
                kind := BasicTokenKind.Separator
            ENDIF
        ENDIF
        VAR token := BasicToken{kind,spelling,start,position-start}
        token:IsLineReference := lineReference .AND. kind == BasicTokenKind.NumberLiteral .AND. value != 38
        RETURN token
    END METHOD

    PRIVATE STATIC METHOD IsSuffix(value AS BYTE) AS LOGIC
        RETURN value == 33 .OR. value == 35 .OR. value == 36 .OR. value == 37
    END METHOD

    PRIVATE STATIC METHOD Matches(bytes AS BYTE[], position AS INT, spelling AS STRING) AS LOGIC
        FOR VAR index := 0 UPTO spelling:Length-1
            IF Upper(At(bytes,position+index)) != (BYTE)spelling[index]
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    INTERNAL STATIC METHOD WithoutNumberSpaces(spelling AS STRING) AS STRING
        RETURN spelling:Replace(" ",""):Replace(e"\t",""):Replace(e"\n","")
    END METHOD

    PRIVATE STATIC METHOD NumberEnd(bytes AS BYTE[], position AS INT, lineReference AS LOGIC) AS INT
        VAR first := At(bytes,position)
        IF first == 38
            position++
            VAR prefix := SkipSpace(bytes,position)
            IF Upper(At(bytes,prefix)) == 72
                position := prefix+1
                DO WHILE IsDigit(At(bytes,position)) .OR. (Upper(At(bytes,position)) >= 65 .AND. Upper(At(bytes,position)) <= 70)
                    position++
                ENDDO
                RETURN position
            ENDIF
            IF Upper(At(bytes,prefix)) == 79
                position := prefix+1
            ENDIF
            RETURN DigitsEnd(bytes,position)
        ENDIF
        IF lineReference
            RETURN IIF(first == 46,position+1,DigitsEnd(bytes,position))
        ENDIF
        position := DigitsEnd(bytes,position)
        VAR following := SkipSpace(bytes,position)
        IF At(bytes,following) == 46
            position := DigitsEnd(bytes,following+1)
            following := SkipSpace(bytes,position)
        ENDIF
        VAR marker := Upper(At(bytes,following))
        // FIN's CHKEL leaves ELSE and EQV to the reserved-word scanner.
        IF marker == 68 .OR. (marker == 69 .AND. !Matches(bytes,following,"ELSE") .AND. !Matches(bytes,following,"EQV"))
            position := following+1
            following := SkipSpace(bytes,position)
            IF At(bytes,following) == 43 .OR. At(bytes,following) == 45
                position := following+1
            ENDIF
            RETURN DigitsEnd(bytes,position)
        ENDIF
        IF At(bytes,following) == 33 .OR. At(bytes,following) == 35 .OR. At(bytes,following) == 37
            position := following+1
        ENDIF
        RETURN position
    END METHOD

    INTERNAL STATIC METHOD DigitsEnd(bytes AS BYTE[], position AS INT) AS INT
        VAR following := SkipSpace(bytes,position)
        DO WHILE IsDigit(At(bytes,following))
            position := following+1
            following := SkipSpace(bytes,position)
        ENDDO
        RETURN position
    END METHOD

    INTERNAL STATIC METHOD IsWordOperator(spelling AS STRING) AS LOGIC
        RETURN spelling == "AND" .OR. spelling == "OR" .OR. spelling == "XOR" .OR. spelling == "EQV" .OR. spelling == "IMP" .OR. spelling == "NOT" .OR. spelling == "MOD"
    END METHOD
END CLASS
