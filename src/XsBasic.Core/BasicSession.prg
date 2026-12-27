USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE _program := BasicProgram{} AS BasicProgram
    PRIVATE INITONLY _variables := BasicVariables{} AS BasicVariables
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE _currentStatement AS BasicAddress?
    PRIVATE _currentParser AS BasicParser?
    PRIVATE _pendingEdit AS BasicEditRequest?
    PRIVATE _errorHandlerLine AS INT
    PRIVATE _handlingError AS LOGIC
    PRIVATE _resumeAddress AS BasicAddress?
    PRIVATE _resumeNext AS BasicAddress?
    PRIVATE _trappedError AS BasicRuntimeException?
    PRIVATE _direct := List<BasicToken>{} AS List<BasicToken>
    PRIVATE INITONLY _dataCursor := BasicDataCursor{} AS BasicDataCursor
    PRIVATE _stopped AS LOGIC
    PRIVATE _lineNumber := -1 AS INT
    PRIVATE _destination AS BasicAddress?
    PRIVATE _continuation AS BasicAddress?
    PRIVATE _traceEnabled AS LOGIC
    PRIVATE INITONLY _returns := Stack<BasicAddress>{} AS Stack<BasicAddress>
    PRIVATE INITONLY _forLoops := List<BasicForFrame>{} AS List<BasicForFrame>
    PRIVATE INITONLY _whileLoops := List<BasicWhileFrame>{} AS List<BasicWhileFrame>
    PUBLIC PROPERTY ExitRequested AS LOGIC AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(output AS TextWriter)
        SELF(TextReader.Null,output)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        SELF(BasicTextTerminal{input,output})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal)
        SELF(terminal,BasicPrinters{})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters)
        SELF(terminal,printers,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters, doubleMath AS LOGIC)
        _terminal := terminal
        _runtime := BasicRuntime{_variables,terminal,printers}
        _runtime:Numeric:DoubleMath := doubleMath
        _terminal:AttachPrinters(printers)
    END CONSTRUCTOR

    PUBLIC METHOD SubmitLine(source AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            IF _autoLine >= 0
                AcceptAutoLine(source)
                RETURN TRUE
            ENDIF
            IF TryEditProgram(source)
                RETURN TRUE
            ENDIF
            IF BasicText.Encode(source):Length > BasicLexer.SourceLimit
                THROW BasicRuntimeException{23}
            ENDIF
            _direct := BasicProgramTokens.FromSource(source,_runtime:Numeric):Tokens
            ExecuteFrom(BasicAddress{-1,0},cancellation)
            _runtime:Printers:FinishReady()
            RETURN TRUE
        CATCH ex AS BasicRuntimeException
            CancelAuto()
            FinishUnhandledError(ex)
        CATCH ex AS IOException
            CancelAuto()
            FinishUnhandledError(FileError(ex))
        CATCH AS OperationCanceledException
            CancelAuto()
            InterruptExecution()
        FINALLY
            _lineNumber := -1
            _currentStatement := NULL
            _currentParser := NULL
            _terminal:PublishSnapshot(TRUE)
        END TRY
        FinishPrinterAfterError()
        RETURN FALSE
    END METHOD

    PUBLIC METHOD RunFile(filename AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            ApplyProgramTransition(LoadProgramFile(filename),BasicProgramTransition.RunProgram)
            IF _destination != NULL
                ExecuteFrom(_destination,cancellation)
            ENDIF
            _runtime:Printers:FinishReady()
            RETURN TRUE
        CATCH ex AS BasicRuntimeException
            FinishUnhandledError(ex)
        CATCH ex AS IOException
            FinishUnhandledError(FileError(ex))
        CATCH AS OperationCanceledException
            InterruptExecution()
        FINALLY
            _lineNumber := -1
            _currentStatement := NULL
            _currentParser := NULL
            _terminal:PublishSnapshot(TRUE)
        END TRY
        FinishPrinterAfterError()
        RETURN FALSE
    END METHOD

    PRIVATE METHOD InterruptExecution() AS VOID
        // BIMISC ENDCON preserves the stored line and statement for CONT.
        IF _currentStatement != NULL .AND. _currentStatement:LineNumber >= 0
            _continuation := _currentStatement
            ReportError("Break")
        ENDIF
    END METHOD

    PRIVATE METHOD ClearExecution() AS VOID
        _variables:Clear()
        _runtime:ClearLanguageState()
        _dataCursor:Reset()
        _returns:Clear()
        _forLoops:Clear()
        _whileLoops:Clear()
        _continuation := NULL
        ResetErrors()
    END METHOD

    PRIVATE METHOD TryEditProgram(source AS STRING) AS LOGIC
        IF !BasicProgram.IsNumberedLine(source)
            RETURN FALSE
        ENDIF
        RefreshProgram(NULL)
        VAR replacement := _program:CopyProgram()
        TRY
            replacement:TryEdit(source,_runtime:Numeric)
        CATCH AS BasicRuntimeException
            _program:LastLineNumber := replacement:LastLineNumber
            THROW
        END TRY
        ReplaceEditedProgram(replacement)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD ReplaceEditedProgram(replacement AS BasicProgram) AS VOID
        _variables:Memory:InstallProgram(replacement,FALSE)
        _program := replacement
        _runtime:GuestMemory:AcceptProgram()
        _runtime:ProgramProtected := replacement:IsProtected
        ClearExecution()
    END METHOD

    PRIVATE METHOD PersistentStackBytes() AS INT
        RETURN _returns:Count*6+_forLoops:Count*16+_whileLoops:Count*8
    END METHOD

    PRIVATE METHOD RequireStack(additionalBytes AS INT) AS VOID
        _variables:Memory:RequireStack(PersistentStackBytes()+additionalBytes)
    END METHOD

    PRIVATE METHOD ReportError(message AS STRING, reportedLine := -2 AS INT) AS VOID
        IF _terminal:Column != 0
            NewLine()
        ENDIF
        WriteText(message)
        VAR reported := IIF(reportedLine == -2,_lineNumber,reportedLine)
        IF reported >= 0
            WriteText(" in "+reported:ToString(CultureInfo.InvariantCulture))
        ENDIF
        NewLine()
    END METHOD

    PRIVATE METHOD WriteText(s AS STRING) AS VOID
        _terminal:WriteText(s)
    END METHOD

    PRIVATE METHOD NewLine() AS VOID
        _terminal:NewLine()
    END METHOD

    PRIVATE METHOD TokensAt(address AS BasicAddress) AS List<BasicToken>
        IF address:LineNumber < 0
            RETURN _direct
        ENDIF
        VAR line := _program:FindLine(address:LineNumber)
        IF line == NULL
            THROW BasicRuntimeException{"Undefined line number"}
        ENDIF
        RETURN line:ExecutionTokens
    END METHOD

    PRIVATE METHOD FollowingLine(number AS INT) AS BasicAddress?
        IF number < 0
            RETURN NULL
        ENDIF
        VAR following := _program:NextLine(number)
        IF following == NULL
            RETURN NULL
        ENDIF
        RETURN BasicAddress{following:Number,0,0,TRUE}
    END METHOD

    PRIVATE METHOD JumpLine(number AS INT) AS VOID
        RefreshProgram(NULL)
        IF _program:FindLine(number) == NULL
            THROW BasicRuntimeException{"Undefined line number"}
        ENDIF
        _destination := BasicAddress{number,0,0,TRUE}
    END METHOD

    PRIVATE METHOD ExecuteFrom(first AS BasicAddress, cancellation AS CancellationToken) AS VOID
        LOCAL address AS BasicAddress?
        address := first
        _stopped := FALSE
        DO WHILE address != NULL .AND. !_stopped .AND. !ExitRequested
            _lineNumber := address:LineNumber
            _runtime:DirectMode := _lineNumber < 0
            _destination := NULL
            _currentStatement := address
            _terminal:WaitUntilReady(cancellation)
            TRY
                IF _traceEnabled .AND. address:EntersLine
                    WriteText("["+address:LineNumber:ToString(CultureInfo.InvariantCulture)+"]")
                ENDIF
                Execute(TokensAt(address),address:TokenIndex,address:NextItemsToSkip,cancellation)
            CATCH ex AS BasicRuntimeException
                IF !TrapError(ex)
                    THROW
                ENDIF
            CATCH ex AS IOException
                VAR basicError := FileError(ex)
                IF !TrapError(basicError)
                    THROW basicError
                ENDIF
            FINALLY
                _variables:ReleaseTemporaries()
            END TRY
            address := _destination ?? FollowingLine(address:LineNumber)
        ENDDO
        IF _handlingError .AND. !_stopped .AND. !ExitRequested
            THROW BasicRuntimeException{19}
        ENDIF
    END METHOD

    PRIVATE METHOD Execute(tokens AS List<BasicToken>, start AS INT, nextItemsToSkip AS INT, cancellation AS CancellationToken) AS VOID
        VAR parser := BasicParser{tokens,_runtime,start,cancellation}
        parser:ProgramBodyAddress := _variables:Memory:BodyAddress(_lineNumber)
        _currentParser := parser
        DO WHILE parser:Position < tokens:Count .AND. !_stopped .AND. _destination == NULL .AND. !ExitRequested
            IF parser:Match(":")
                LOOP
            ENDIF
            VAR statementStart := parser:Position
            _currentStatement := BasicAddress{_lineNumber,statementStart,nextItemsToSkip}
            _runtime:PersistentStackBytes := PersistentStackBytes()
            _terminal:PublishSnapshot(FALSE)
            _terminal:WaitUntilReady(cancellation)
            VAR keyword := IIF(parser:PeekKind() == BasicTokenKind.Identifier,"",parser:Peek())
            SWITCH keyword
            CASE "WRITE"
                parser:Take()
                BasicOutputFormatter.Write(parser,_terminal)
            CASE "KEY"
                parser:Take()
                ExecuteKeyCommand(parser,cancellation)
            CASE "PRINT"
                parser:Take()
                BasicOutputFormatter.Print(parser,_terminal)
            CASE "LPRINT"
                parser:Take()
                BasicOutputFormatter.Print(parser,_runtime:Printers:GetPort(1))
            CASE "LCOPY"
                parser:Take()
                ExecuteLcopy(parser)
            CASE "SCREEN"
            CASE "PCOPY"
            CASE "CLS"
            CASE "LOCATE"
            CASE "COLOR"
            CASE "PALETTE"
            CASE "WIDTH"
            CASE "VIEW"
                parser:Take()
                ExecuteTextCommand(parser,keyword,cancellation)
            CASE "PSET"
            CASE "PRESET"
            CASE "WINDOW"
            CASE "CIRCLE"
            CASE "PAINT"
            CASE "DRAW"
                parser:Take()
                ExecuteGraphicsCommand(parser,keyword,cancellation)
            CASE "GET"
            CASE "PUT"
                parser:Take()
                IF parser:Peek() != "(" .AND. parser:Peek() != "STEP"
                    THROW BasicRuntimeException{2}
                ENDIF
                ExecuteGraphicsCommand(parser,keyword,cancellation)
            CASE "INPUT"
                parser:Take()
                ReadConsoleInput(parser,FALSE,cancellation)
            CASE "LINE"
                parser:Take()
                IF parser:Match("INPUT")
                    ReadConsoleInput(parser,TRUE,cancellation)
                ELSE
                    ExecuteGraphicsLine(parser,cancellation)
                ENDIF
            CASE "REM"
            CASE "'"
            CASE "ELSE"
                RETURN
            CASE "DATA"
                parser:Take()
                IF parser:PeekKind() == BasicTokenKind.DataText
                    parser:Take()
                ENDIF
            CASE "LET"
                parser:Take()
                AssignValue(parser)
            CASE "LSET"
            CASE "RSET"
                parser:Take()
                AssignJustifiedString(parser,keyword == "RSET")
            CASE "MID$"
                parser:Take()
                AssignSubstring(parser,statementStart)
            CASE "DEF"
                parser:Take()
                IF parser:Match("SEG")
                    ExecuteDefSegment(parser)
                ELSE
                    DefineFunction(parser)
                ENDIF
            CASE "POKE"
                parser:Take()
                ExecutePoke(parser)
            CASE "OUT"
                parser:Take()
                ExecuteOut(parser)
            CASE "WAIT"
                parser:Take()
                ExecuteWait(parser,cancellation)
            CASE "BLOAD"
            CASE "BSAVE"
                parser:Take()
                ExecuteMemoryImage(parser,keyword == "BSAVE")
            CASE "RANDOMIZE"
                parser:Take()
                Randomize(parser,cancellation)
            CASE "DEFINT"
            CASE "DEFSTR"
            CASE "DEFSNG"
            CASE "DEFDBL"
                parser:Take()
                DefineTypes(parser,keyword)
            CASE "DIM"
                parser:Take()
                REPEAT
                    _variables:Dimension(parser:ReadReference())
                UNTIL !parser:Match(",")
            CASE "OPTION"
                parser:Take()
                parser:Require("BASE")
                VAR baseText := parser:Take()
                IF baseText != "0" .AND. baseText != "1"
                    THROW BasicRuntimeException{"Syntax error"}
                ENDIF
                _variables:OptionBase(Int32.Parse(baseText,CultureInfo.InvariantCulture))
            CASE "ERASE"
                parser:Take()
                REPEAT
                    _variables:Erase(ReadVariableName(parser))
                UNTIL !parser:Match(",")
            CASE "SWAP"
                parser:Take()
                VAR left := parser:ReadReference()
                parser:Require(",")
                VAR right := parser:ReadReference()
                RequireEnd(parser)
                _variables:Swap(left,right)
            CASE "READ"
                parser:Take()
                ReadData(parser)
            CASE "RESTORE"
                parser:Take()
                RestoreData(parser)
            CASE "IF"
                parser:Take()
                Conditional(parser)
                LOOP
            CASE "RUN"
            CASE "LOAD"
            CASE "SAVE"
            CASE "MERGE"
            CASE "NEW"
            CASE "LIST"
            CASE "LLIST"
                parser:Take()
                ExecuteProgramCommand(keyword,parser,cancellation)
                IF _stopped .OR. _destination != NULL
                    RETURN
                ENDIF
            CASE "DELETE"
            CASE "RENUM"
            CASE "EDIT"
            CASE "AUTO"
                parser:Take()
                ExecuteEditorCommand(keyword,parser)
                _stopped := TRUE
                RETURN
            CASE "GOTO"
                parser:Take()
                JumpLine(ReadLineNumber(parser))
                RETURN
            CASE "GOSUB"
                parser:Take()
                VAR target := ReadLineNumber(parser)
                RequireStack(6)
                _returns:Push(BasicAddress{_lineNumber,parser:Position})
                JumpLine(target)
                RETURN
            CASE "RETURN"
                parser:Take()
                IF _returns:Count == 0
                    THROW BasicRuntimeException{"RETURN without GOSUB"}
                ENDIF
                VAR address := _returns:Pop()
                IF !AtEnd(parser)
                    JumpLine(ReadLineNumber(parser))
                ELSE
                    _destination := address
                ENDIF
                RETURN
            CASE "ON"
                parser:Take()
                IF parser:Match("ERROR")
                    OnError(parser)
                ELSE
                    CalculatedJump(parser)
                ENDIF
            CASE "ERROR"
                parser:Take()
                VAR code := BasicArithmetic.IntegerValue(parser:Expression(1))
                RequireEnd(parser)
                IF code < 1 .OR. code > 255
                    THROW BasicRuntimeException{5}
                ENDIF
                THROW BasicRuntimeException{code}
            CASE "RESUME"
                parser:Take()
                ResumeError(parser)
            CASE "FOR"
                parser:Take()
                BeginFor(parser)
            CASE "NEXT"
                parser:Take()
                NextFor(parser,nextItemsToSkip)
                nextItemsToSkip := 0
            CASE "WHILE"
                parser:Take()
                BeginWhile(parser,statementStart)
            CASE "WEND"
                parser:Take()
                EndWhile(parser,statementStart)
            CASE "TRON"
            CASE "TROFF"
                parser:Take()
                RequireEnd(parser)
                _traceEnabled := keyword == "TRON"
            CASE "CLEAR"
                parser:Take()
                ExecuteClear(parser)
            CASE "END"
            CASE "STOP"
                parser:Take()
                RequireEnd(parser)
                _continuation := IIF(_lineNumber >= 0,BasicAddress{_lineNumber,parser:Position},NULL)
                IF keyword == "STOP"
                    ReportError("Break")
                ELSE
                    _handlingError := FALSE
                ENDIF
                _stopped := TRUE
                RETURN
            CASE "CONT"
                parser:Take()
                RefreshProgram(NULL)
                IF _continuation == NULL
                    THROW BasicRuntimeException{"Can't continue"}
                ENDIF
                _destination := _continuation
                _continuation := NULL
                RETURN
            CASE "SYSTEM"
                parser:Take()
                RequireEnd(parser)
                SELF:ExitRequested := TRUE
                RETURN
            OTHERWISE
                AssignValue(parser)
            END SWITCH
            _variables:ReleaseTemporaries()
            IF _destination == NULL .AND. !AtEnd(parser)
                THROW BasicRuntimeException{"Syntax error"}
            ENDIF
            IF _lineNumber >= 0 .AND. _runtime:GuestMemory:ProgramDirty
                // A stored POKE may edit the next statement on this line.
                // Resume through its new token projection at the same byte.
                _destination := RefreshProgram(BasicAddress{_lineNumber,parser:Position})
                RETURN
            ENDIF
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD ReadVariableName(parser AS BasicParser) AS STRING
        IF parser:PeekKind() != BasicTokenKind.Identifier
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        RETURN parser:Take()
    END METHOD

    PRIVATE METHOD AssignValue(parser AS BasicParser) AS VOID
        VAR reference := parser:ReadReference()
        _variables:EnsureReference(reference)
        parser:Require("=")
        VAR result := parser:Expression(1)
        RequireEnd(parser)
        _variables:SetValue(reference,result)
    END METHOD

    PRIVATE STATIC METHOD ReadLineNumber(parser AS BasicParser) AS INT
        IF !Int32.TryParse(parser:Take(), NumberStyles.None, CultureInfo.InvariantCulture, OUT VAR number) .OR. number > 65529
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        RETURN number
    END METHOD

    PRIVATE STATIC METHOD AtEnd(parser AS BasicParser) AS LOGIC
        RETURN parser:AtStatementEnd()
    END METHOD

    PRIVATE STATIC METHOD RequireEnd(parser AS BasicParser) AS VOID
        IF !AtEnd(parser)
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
    END METHOD

END CLASS
