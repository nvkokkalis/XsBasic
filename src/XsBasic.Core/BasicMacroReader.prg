USING System
USING System.Text
USING System.Threading
NAMESPACE XsBasic.Core

// DRAW and PLAY share the character-oriented MACLNG grammar. Delegate
// BASIC variable/array expressions to the ordinary interpreter parser.
INTERNAL SEALED CLASS BasicMacroReader
    PRIVATE INITONLY _source AS STRING
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE INITONLY _cancellation AS CancellationToken
    PRIVATE INITONLY _singleSeparators AS LOGIC
    PRIVATE _position AS INT
    PRIVATE _previous AS CHAR

    PUBLIC CONSTRUCTOR(source AS STRING, runtime AS BasicRuntime, cancellation AS CancellationToken, singleSeparators := FALSE AS LOGIC)
        _source := source
        _runtime := runtime
        _cancellation := cancellation
        _singleSeparators := singleSeparators
    END CONSTRUCTOR

    PRIVATE METHOD SkipSpaces() AS VOID
        DO WHILE _position < _source:Length .AND. _source[_position] == ' '
            _position++
        ENDDO
    END METHOD

    PUBLIC METHOD AtEnd() AS LOGIC
        SkipSpaces()
        RETURN _position >= _source:Length
    END METHOD

    PUBLIC METHOD Peek() AS CHAR
        RETURN IIF(AtEnd(),(CHAR)0,Char.ToUpperInvariant(_source[_position]))
    END METHOD

    PUBLIC METHOD Take() AS CHAR
        IF AtEnd()
            THROW BasicRuntimeException{5}
        ENDIF
        VAR value := Char.ToUpperInvariant(_source[_position])
        // MML permits one separator between commands. This includes a
        // semicolon already consumed by a numeric or variable argument.
        IF _singleSeparators .AND. value == ';' .AND. (_previous == (CHAR)0 .OR. _previous == ';')
            THROW BasicRuntimeException{5}
        ENDIF
        _position++
        _previous := value
        RETURN value
    END METHOD

    PUBLIC METHOD Match(value AS CHAR) AS LOGIC
        IF !AtEnd() .AND. Peek() == value
            Take()
            RETURN TRUE
        ENDIF
        RETURN FALSE
    END METHOD

    PUBLIC METHOD Require(value AS CHAR) AS VOID
        IF !Match(value)
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD ReadNumber(allowDefault AS LOGIC, defaultNumber AS INT, wordMagnitude := FALSE AS LOGIC) AS INT
        VAR nextCharacter := Peek()
        IF AtEnd() .OR. (nextCharacter >= 'A' .AND. nextCharacter <= 'Z')
            IF allowDefault
                RETURN defaultNumber
            ENDIF
            THROW BasicRuntimeException{5}
        ENDIF
        VAR sign := 1
        // VALSC3 processes successive signs before the numeric argument.
        DO WHILE Peek() == '+' .OR. Peek() == '-'
            IF Take() == '-'
                sign := -sign
            ENDIF
        ENDDO
        IF Match(';')
            RETURN 0
        ENDIF
        LOCAL number AS INT
        IF Match('=')
            number := BasicArithmetic.IntegerValue(ReadVariable())
        ELSE
            IF Peek() < '0' .OR. Peek() > '9'
                THROW BasicRuntimeException{5}
            ENDIF
            number := 0
            VAR maximum := IIF(wordMagnitude,65535,32768)
            DO WHILE Peek() >= '0' .AND. Peek() <= '9'
                number := number*10+(INT)Take()-(INT)'0'
                IF number > maximum
                    THROW BasicRuntimeException{5}
                ENDIF
            ENDDO
            Match(';')
        ENDIF
        number *= sign
        IF wordMagnitude
            // MACLNG VALSC2 rejects unsigned carry, and VALSC3 negates
            // the result in a word. DRAW movement interprets it as signed.
            RETURN BasicValueBytes.SignedWord(number & 0xffff)
        ENDIF
        IF number < -32768 .OR. number > 32767
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN number
    END METHOD

    PUBLIC METHOD ReadVariable() AS BasicValue
        // MACLNG SCNVAR recognizes the three raw VARPTR$ bytes before
        // fetching, skipping spaces or uppercasing textual variable names.
        IF _position+3 <= _source:Length
            VAR pointerBytes := _runtime:CodePage:Encode(_source:Substring(_position,3))
            IF pointerBytes[0] < 9
                _position += 3
                VAR kind := BasicVariableLayout.Kind(pointerBytes[0])
                RETURN _runtime:Variables:Memory:ReadValue(BasicValueBytes.ReadWord(pointerBytes,1),kind)
            ENDIF
        ENDIF
        // SCNVAR copies characters through FETCHZ, so ASCII spaces are
        // skipped and letters uppercased throughout the reference. Its
        // 40-character buffer includes the terminating semicolon.
        IF Peek() < 'A' .OR. Peek() > 'Z'
            THROW BasicRuntimeException{5}
        ENDIF
        VAR referenceText := StringBuilder{}
        DO WHILE !Match(';')
            IF referenceText:Length == 39
                THROW BasicRuntimeException{5}
            ENDIF
            referenceText:Append(Take())
        ENDDO
        VAR parser := BasicParser{BasicLexer.Tokenize(referenceText:ToString(),_runtime:CodePage),_runtime,0,_cancellation}
        TRY
            VAR reference := parser:ReadReference()
            IF parser:Position != parser:Tokens:Count
                THROW BasicRuntimeException{5}
            ENDIF
            RETURN _runtime:Variables:GetValue(reference)
        CATCH ex AS BasicRuntimeException
            IF ex:Code == 2 .OR. ex:Code == 22
                THROW BasicRuntimeException{5}
            ENDIF
            THROW ex
        END TRY
    END METHOD
END CLASS
