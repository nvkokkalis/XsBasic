USING System
USING System.Threading
NAMESPACE XsBasic.Core

// DRAW has its own character-oriented grammar (MACLNG.ASM). Delegate BASIC
// variable/array expressions to the ordinary interpreter parser.
INTERNAL SEALED CLASS BasicDrawMacroReader
    PRIVATE INITONLY _source AS STRING
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE INITONLY _cancellation AS CancellationToken
    PRIVATE _position AS INT

    PUBLIC CONSTRUCTOR(source AS STRING, runtime AS BasicRuntime, cancellation AS CancellationToken)
        _source := source
        _runtime := runtime
        _cancellation := cancellation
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
        _position++
        RETURN value
    END METHOD

    PUBLIC METHOD Match(value AS CHAR) AS LOGIC
        IF !AtEnd() .AND. Peek() == value
            _position++
            RETURN TRUE
        ENDIF
        RETURN FALSE
    END METHOD

    PUBLIC METHOD Require(value AS CHAR) AS VOID
        IF !Match(value)
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD ReadNumber(allowDefault AS LOGIC, defaultNumber AS INT) AS INT
        VAR nextCharacter := Peek()
        IF AtEnd() .OR. (nextCharacter >= 'A' .AND. nextCharacter <= 'Z')
            IF allowDefault
                RETURN defaultNumber
            ENDIF
            THROW BasicRuntimeException{5}
        ENDIF
        IF Match(';')
            RETURN 0
        ENDIF
        VAR sign := 1
        IF Match('-')
            sign := -1
        ELSE
            Match('+')
        ENDIF
        LOCAL number AS INT
        IF Match('=')
            number := BasicArithmetic.IntegerValue(ReadVariable())
        ELSE
            IF Peek() < '0' .OR. Peek() > '9'
                THROW BasicRuntimeException{5}
            ENDIF
            number := 0
            DO WHILE Peek() >= '0' .AND. Peek() <= '9'
                number := number*10+(INT)Take()-(INT)'0'
                IF number > 32768
                    THROW BasicRuntimeException{5}
                ENDIF
            ENDDO
            Match(';')
        ENDIF
        number *= sign
        IF number < -32768 .OR. number > 32767
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN number
    END METHOD

    PUBLIC METHOD ReadVariable() AS BasicValue
        // MACLNG SCNVAR recognizes the three raw VARPTR$ bytes before
        // fetching, skipping spaces or uppercasing textual variable names.
        IF _position+3 <= _source:Length
            VAR pointerBytes := BasicText.Encode(_source:Substring(_position,3))
            IF pointerBytes[0] < 9
                _position += 3
                VAR kind := BasicVariableLayout.Kind(pointerBytes[0])
                RETURN _runtime:Variables:Memory:ReadValue(BasicValueBytes.ReadWord(pointerBytes,1),kind)
            ENDIF
        ENDIF
        SkipSpaces()
        VAR start := _position
        VAR finish := _source:IndexOf(';',start)
        IF finish <= start .OR. finish-start > 40
            THROW BasicRuntimeException{5}
        ENDIF
        VAR referenceText := _source:Substring(start,finish-start)
        _position := finish+1
        VAR parser := BasicParser{BasicLexer.Tokenize(referenceText),_runtime,0,_cancellation}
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
