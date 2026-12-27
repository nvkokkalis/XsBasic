USING System
USING System.Globalization
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicEditRequest
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY CursorOffset AS INT AUTO GET
    PUBLIC PROPERTY AfterError AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(text AS STRING, cursorOffset AS INT, afterError AS LOGIC)
        SELF:Text := text
        SELF:CursorOffset := cursorOffset
        SELF:AfterError := afterError
    END CONSTRUCTOR
END CLASS

PUBLIC PARTIAL CLASS BasicSession
    INTERNAL METHOD TakeEditRequest() AS BasicEditRequest?
        VAR request := _pendingEdit
        _pendingEdit := NULL
        RETURN request
    END METHOD

    PRIVATE METHOD ReadListingLineNumber(parser AS BasicParser) AS INT
        IF parser:Match(".")
            RETURN _program:LastLineNumber
        ENDIF
        IF AtEnd(parser)
            THROW BasicRuntimeException{8}
        ENDIF
        RETURN ReadLineNumber(parser)
    END METHOD

    PRIVATE STATIC METHOD ListedLine(entry AS BasicProgramLine) AS STRING
        RETURN entry:Number:ToString(CultureInfo.InvariantCulture)+" "+entry:Source
    END METHOD

    PRIVATE METHOD RequestEdit(number AS INT, sourceOffset AS INT, afterError AS LOGIC) AS VOID
        VAR entry := _program:GetLine(number)
        IF entry == NULL
            THROW BasicRuntimeException{8}
        ENDIF
        _program:LastLineNumber := number
        VAR text := ListedLine(entry)
        VAR cursorOffset := IIF(afterError,text:Length-entry:Source:Length+Math.Clamp(sourceOffset,0,entry:Source:Length),0)
        _pendingEdit := BasicEditRequest{text,cursorOffset,afterError}
    END METHOD

    PRIVATE METHOD RequestErrorEdit() AS VOID
        VAR entry := _program:GetLine(_lineNumber)
        IF entry == NULL
            RETURN
        ENDIF
        VAR offset := 0
        IF _currentParser != NULL
            VAR position := _currentParser:Position
            offset := IIF(position < entry:ExecutionTokens:Count,entry:ExecutionTokens[position]:Position,entry:Source:Length)
        ENDIF
        RequestEdit(_lineNumber,offset,TRUE)
    END METHOD
END CLASS
