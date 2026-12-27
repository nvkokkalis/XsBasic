NAMESPACE XsBasic.Core

// A virtual parallel adapter shares each numbered printer's byte spool.
// Data is delivered once on assertion of the active-low strobe line.
INTERNAL SEALED CLASS BasicParallelPort
    PRIVATE INITONLY _printer AS BasicPrinterSpool
    PRIVATE INITONLY _errors AS BasicDosErrors
    PRIVATE INITONLY _number AS INT
    PRIVATE _data AS BYTE
    PRIVATE _control := 0x0C AS BYTE
    INTERNAL PROPERTY BaseAddress AS INT AUTO GET

    INTERNAL CONSTRUCTOR(printer AS BasicPrinterSpool, errors AS BasicDosErrors, number AS INT, address AS INT)
        _printer := printer
        _errors := errors
        _number := number
        BaseAddress := address
    END CONSTRUCTOR

    INTERNAL METHOD Contains(port AS INT) AS LOGIC
        RETURN port >= BaseAddress .AND. port < BaseAddress+3
    END METHOD

    INTERNAL METHOD Read(port AS INT) AS INT
        SWITCH port-BaseAddress
        CASE 0
            RETURN _data
        CASE 1
            IF _printer:IsFaulted
                RETURN 0x10
            ENDIF
            RETURN 0x98 | IIF((_control & 1) == 0,0x40,0)
        OTHERWISE
            RETURN _control
        END SWITCH
    END METHOD

    INTERNAL METHOD Write(port AS INT, value AS BYTE) AS VOID
        SWITCH port-BaseAddress
        CASE 0
            _data := value
        CASE 2
            VAR asserted := (_control & 1) == 0 .AND. (value & 1) != 0
            _control := (BYTE)(value & 31)
            IF asserted
                _errors:Begin(BasicFileSpec{(BasicFileDevice)((INT)BasicFileDevice.Printer1+_number-1)})
                _printer:WriteFileByte(_data,255,TRUE,FALSE)
            ENDIF
        END SWITCH
    END METHOD
END CLASS
