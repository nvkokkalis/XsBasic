NAMESPACE XsBasic.Core

// MATH1 OVFLS/DIV0S either invoke ON ERROR or print a diagnostic and
// return the signed maximum floating value. FIN and FPWR limit diagnostics
// to one for the entire numeric operation.
INTERNAL SEALED CLASS BasicNumericContext
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _errors AS BasicErrorState
    PRIVATE _limitedDepth AS INT
    PRIVATE _diagnosed AS LOGIC
    INTERNAL PROPERTY DoubleMath AS LOGIC AUTO GET SET

    INTERNAL CONSTRUCTOR(terminal AS BasicTextTerminal, errors AS BasicErrorState)
        _terminal := terminal
        _errors := errors
    END CONSTRUCTOR

    INTERNAL METHOD BeginLimitedWarnings() AS VOID
        IF _limitedDepth == 0
            _diagnosed := FALSE
        ENDIF
        _limitedDepth++
    END METHOD

    INTERNAL METHOD EndLimitedWarnings() AS VOID
        _limitedDepth--
    END METHOD

    INTERNAL METHOD Recover(code AS INT, sign AS INT, precision AS INT) AS BasicMbf
        IF _errors:HandlerLine != 0
            THROW BasicRuntimeException{code}
        ENDIF
        IF _limitedDepth == 0 .OR. !_diagnosed
            _terminal:WriteText(BasicErrors.MessageFor(code))
            _terminal:NewLine()
            _diagnosed := TRUE
        ENDIF
        RETURN BasicMbf.Maximum(sign,precision)
    END METHOD
END CLASS
