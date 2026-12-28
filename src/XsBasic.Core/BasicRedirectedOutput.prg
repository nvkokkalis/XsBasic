USING System
USING System.IO
NAMESPACE XsBasic.Core

// DOS standard output redirected to a sequential stream uses an independent
// byte-sized column counter (GIO86 UPDPOS) and unlimited width.
INTERNAL SEALED CLASS BasicRedirectedOutput IMPLEMENTS IBasicOutputDevice
    PRIVATE INITONLY _writer AS TextWriter
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE _column AS INT
    PUBLIC PROPERTY Width AS INT => 255
    PUBLIC PROPERTY Column AS INT => _column

    INTERNAL CONSTRUCTOR(writer AS TextWriter, codePage := NULL AS BasicCodePage?)
        _writer := writer
        _codePage := codePage ?? BasicCodePage.Default
    END CONSTRUCTOR

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        VAR bytes := _codePage:Encode(text)
        _writer:Write(text)
        FOREACH character AS BYTE IN bytes
            IF character >= 32
                _column := (_column+1) & 255
            ELSEIF character == 13
                _column := 0
            ELSEIF character == 8
                _column := Math.Max(0,_column-1)
            ENDIF
        NEXT
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _writer:Write(e"\r\n")
        _column := 0
    END METHOD
END CLASS
