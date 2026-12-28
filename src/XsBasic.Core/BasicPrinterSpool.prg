USING System
USING System.IO
NAMESPACE XsBasic.Core

// GIOLPT LPTINI/LPTSOT and GIO86 CRIFEL/UPDPOS. Bytes go to an injected
// printer stream, or to the session's in-memory spool by default.
PUBLIC SEALED CLASS BasicPrinterSpool IMPLEMENTS IBasicOutputDevice
    PRIVATE INITONLY _stream AS Stream
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE _lastWasCr AS LOGIC
    PRIVATE _faulted AS LOGIC
    PUBLIC PROPERTY Width AS INT AUTO GET PRIVATE SET := 80
    PUBLIC PROPERTY Column AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY Position AS INT => (Column+1) & 255
    INTERNAL PROPERTY IsFaulted AS LOGIC => _faulted

    PUBLIC CONSTRUCTOR()
        SELF(MemoryStream{})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(destination AS Stream, codePage := NULL AS BasicCodePage?)
        IF !destination:CanWrite
            THROW ArgumentException{"The printer spool stream must be writable."}
        ENDIF
        _stream := destination
        _codePage := codePage ?? BasicCodePage.Default
    END CONSTRUCTOR

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        IF columns < 1 .OR. columns > 255
            THROW BasicRuntimeException{5}
        ENDIF
        Width := columns
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        _faulted := FALSE
        FOREACH character AS BYTE IN _codePage:Encode(text)
            WriteFileByte(character,Width,FALSE,FALSE)
        NEXT
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        WriteText(e"\r\n")
    END METHOD

    INTERNAL METHOD WriteFileByte(character AS BYTE, width AS INT, binaryMode AS LOGIC, suppressLineFeed AS LOGIC) AS VOID
        _faulted := FALSE
        IF binaryMode
            WriteRawByte(character)
            RETURN
        ENDIF
        IF character >= 32 .AND. width != 255 .AND. Column >= width
            WriteCharacter(13,suppressLineFeed)
            WriteCharacter(10,suppressLineFeed)
        ENDIF
        WriteCharacter(character,suppressLineFeed)
    END METHOD

    INTERNAL METHOD WriteRawByte(character AS BYTE) AS VOID
        TRY
            _stream:WriteByte(character)
        CATCH AS IOException
            _faulted := TRUE
            THROW
        END TRY
    END METHOD

    PRIVATE METHOD WriteCharacter(character AS BYTE, suppressLineFeed AS LOGIC) AS VOID
        TRY
            IF character != 10 .OR. !_lastWasCr
                _stream:WriteByte(character)
            ENDIF
            _lastWasCr := character == 13
            IF character == 13
                Column := 0
                IF !suppressLineFeed
                    _stream:WriteByte(10)
                ENDIF
            ELSEIF character == 8
                Column := Math.Max(0,Column-1)
            ELSEIF character >= 32
                Column := (Column+1) & 255
            ENDIF
        CATCH AS IOException
            _faulted := TRUE
            THROW
        END TRY
    END METHOD

    PUBLIC METHOD FinishReady() AS VOID
        IF _faulted
            RETURN
        ENDIF
        TRY
            IF Column != 0
                NewLine()
            ENDIF
            _stream:Flush()
        CATCH AS IOException
            _faulted := TRUE
            THROW
        END TRY
    END METHOD

    PUBLIC METHOD GetBytes() AS BYTE[]
        IF _stream IS MemoryStream
            RETURN ((MemoryStream)_stream):ToArray()
        ENDIF
        THROW InvalidOperationException{"The printer uses an external stream."}
    END METHOD
END CLASS

PUBLIC SEALED CLASS BasicPrinters
    PRIVATE INITONLY _ports AS BasicPrinterSpool[]
    PUBLIC PROPERTY CodePage AS BasicCodePage AUTO GET

    PUBLIC CONSTRUCTOR()
        SELF(NULL)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(firstDestination AS Stream?, codePage := NULL AS BasicCodePage?)
        SELF:CodePage := codePage ?? BasicCodePage.Default
        _ports := <BasicPrinterSpool>{BasicPrinterSpool{firstDestination ?? MemoryStream{},SELF:CodePage},BasicPrinterSpool{MemoryStream{},SELF:CodePage},BasicPrinterSpool{MemoryStream{},SELF:CodePage}}
    END CONSTRUCTOR

    PUBLIC METHOD GetPort(number AS INT) AS BasicPrinterSpool
        IF number < 0 .OR. number > 3
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN _ports[Math.Max(number,1)-1]
    END METHOD

    PUBLIC METHOD FinishReady() AS VOID
        // FINLPT completes a partial LPT1 line on returning to direct mode.
        _ports[0]:FinishReady()
    END METHOD
END CLASS
