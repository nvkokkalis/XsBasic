USING System
USING System.Collections.Generic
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
    PRIVATE _autoLine := -1 AS INT
    PRIVATE _autoIncrement := 10 AS INT

    PRIVATE METHOD ExecuteEditorCommand(keyword AS STRING, parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        SWITCH keyword
        CASE "AUTO"
            BeginAuto(parser)
        CASE "DELETE"
            ReadProgramRange(parser,OUT VAR low,OUT VAR high)
            RequireEnd(parser)
            VAR replacement := _program:CopyProgram()
            replacement:DeleteRange(low,high)
            ReplaceEditedProgram(replacement)
        CASE "RENUM"
            RenumberProgram(parser)
        CASE "EDIT"
            EditProgram(parser)
        END SWITCH
    END METHOD

    INTERNAL PROPERTY AutoPrompt AS STRING?
        GET
            IF _autoLine < 0
                RETURN NULL
            ENDIF
            RETURN _autoLine:ToString(CultureInfo.InvariantCulture)+IIF(_program:FindLine(_autoLine) == NULL," ","*")
        END GET
    END PROPERTY

    INTERNAL METHOD CancelAuto() AS VOID
        _autoLine := -1
    END METHOD

    PRIVATE METHOD BeginAuto(parser AS BasicParser) AS VOID
        _program:RequireReadable()
        LOCAL first := 10 AS INT
        LOCAL increment := 10 AS INT
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            first := ReadListingLineNumber(parser)
        ENDIF
        IF parser:Match(",")
            increment := IIF(AtEnd(parser),_autoIncrement,ReadLineNumber(parser))
        ENDIF
        RequireEnd(parser)
        IF increment == 0
            THROW BasicRuntimeException{5}
        ENDIF
        _autoLine := first
        _autoIncrement := increment
    END METHOD

    PRIVATE METHOD AcceptAutoLine(source AS STRING) AS VOID
        VAR existingPrompt := _program:FindLine(_autoLine) != NULL
        IF !BasicProgram.TryReadNumberedLine(source,OUT VAR number,OUT VAR body)
            // Headless callers may supply just the body, as redirected input
            // does. The native editor submits the full editable logical line.
            source := AutoPrompt+source
            IF !BasicProgram.TryReadNumberedLine(source,OUT number,OUT body)
                THROW BasicRuntimeException{2}
            ENDIF
        ENDIF
        IF existingPrompt .AND. body:StartsWith('*')
            body := body:Substring(1)
        ENDIF
        VAR following := number+_autoIncrement
        IF String.IsNullOrWhiteSpace(body)
            // MAIN preserves an existing line on empty automatic input.
            _program:LastLineNumber := number
            IF following > 65529
                THROW BasicRuntimeException{8}
            ENDIF
        ELSE
            TryEditProgram(number:ToString(CultureInfo.InvariantCulture)+body)
        ENDIF
        ClearExecution()
        _autoLine := IIF(following > 65529,-1,following)
    END METHOD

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

    PRIVATE METHOD ReadProgramRange(parser AS BasicParser, low OUT INT, high OUT INT) AS VOID
        low := 0
        high := 65529
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            IF !parser:Match("-")
                low := ReadListingLineNumber(parser)
                IF !parser:Match("-")
                    high := low
                ELSEIF !AtEnd(parser) .AND. parser:Peek() != ","
                    high := ReadListingLineNumber(parser)
                ENDIF
            ELSEIF !AtEnd(parser) .AND. parser:Peek() != ","
                high := ReadListingLineNumber(parser)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD EditProgram(parser AS BasicParser) AS VOID
        LOCAL target AS INT
        IF parser:Match(".")
            target := _program:LastLineNumber
        ELSEIF AtEnd(parser)
            THROW BasicRuntimeException{8}
        ELSEIF !Int32.TryParse(parser:Take(),NumberStyles.None,CultureInfo.InvariantCulture,OUT target) .OR. target > 65529
            THROW BasicRuntimeException{5}
        ENDIF
        IF !AtEnd(parser)
            THROW BasicRuntimeException{5}
        ENDIF
        RequestEdit(target,0,FALSE)
    END METHOD

    PRIVATE METHOD RequestEdit(number AS INT, sourceOffset AS INT, afterError AS LOGIC) AS VOID
        _program:LastLineNumber := number
        VAR entry := _program:GetLine(number)
        IF entry == NULL
            THROW BasicRuntimeException{8}
        ENDIF
        VAR text := entry:Listing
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

    PRIVATE METHOD RenumberProgram(parser AS BasicParser) AS VOID
        LOCAL first := 10 AS INT
        LOCAL old := 0 AS INT
        LOCAL increment := 10 AS INT
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            first := ReadListingLineNumber(parser)
        ENDIF
        IF parser:Match(",")
            IF !AtEnd(parser) .AND. parser:Peek() != ","
                old := ReadListingLineNumber(parser)
            ENDIF
            IF parser:Match(",")
                IF AtEnd(parser)
                    THROW BasicRuntimeException{5}
                ENDIF
                increment := ReadLineNumber(parser)
                IF increment == 0
                    THROW BasicRuntimeException{5}
                ENDIF
            ENDIF
        ENDIF
        RequireEnd(parser)
        VAR diagnostics := List<STRING>{}
        VAR replacement := _program:CopyProgram()
        VAR numbers := replacement:Renumber(first,old,increment,diagnostics)
        _variables:Memory:InstallProgram(replacement,TRUE)
        _program := replacement
        _runtime:GuestMemory:AcceptProgram()
        RemapProgramAddresses(numbers)
        FOREACH diagnostic AS STRING IN diagnostics
            IF _terminal:Column != 0
                NewLine()
            ENDIF
            WriteText(diagnostic)
            NewLine()
        NEXT
    END METHOD

    // RESEQ changes only line-number fields and line-reference payloads.
    // Token positions remain stable, so retained control addresses can be
    // relocated without discarding variables or a suspended execution.
    PRIVATE METHOD RemapProgramAddresses(numbers AS IReadOnlyDictionary<INT,INT>) AS VOID
        IF _continuation != NULL
            _continuation := RemapAddress(_continuation,numbers)
        ENDIF
        IF _currentStatement != NULL
            _currentStatement := RemapAddress(_currentStatement,numbers)
        ENDIF
        IF _resumeAddress != NULL
            _resumeAddress := RemapAddress(_resumeAddress,numbers)
        ENDIF
        IF _resumeNext != NULL
            _resumeNext := RemapAddress(_resumeNext,numbers)
        ENDIF
        IF _errorHandlerLine != 0 .AND. numbers:TryGetValue(_errorHandlerLine,OUT VAR handlerLine)
            _errorHandlerLine := handlerLine
        ENDIF
        VAR returns := _returns:ToArray()
        _returns:Clear()
        FOR VAR index := returns:Length-1 DOWNTO 0
            _returns:Push(RemapAddress(returns[index],numbers))
        NEXT
        FOR VAR index := 0 UPTO _forLoops:Count-1
            VAR frame := _forLoops[index]
            _forLoops[index] := BasicForFrame{frame:VariableName,frame:Limit,frame:Increment,RemapAddress(frame:Body,numbers)}
        NEXT
        FOR VAR index := 0 UPTO _whileLoops:Count-1
            VAR frame := _whileLoops[index]
            _whileLoops[index] := BasicWhileFrame{RemapAddress(frame:Condition,numbers),RemapAddress(frame:Closing,numbers)}
        NEXT
    END METHOD

    PRIVATE STATIC METHOD RemapAddress(address AS BasicAddress, numbers AS IReadOnlyDictionary<INT,INT>) AS BasicAddress
        IF numbers:TryGetValue(address:LineNumber,OUT VAR number)
            RETURN BasicAddress{number,address:TokenIndex,address:NextItemsToSkip,address:EntersLine}
        ENDIF
        RETURN address
    END METHOD
END CLASS
