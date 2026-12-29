USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession IMPLEMENTS IDisposable
    PRIVATE _program AS BasicProgram
    PRIVATE INITONLY _variables AS BasicVariables
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE _currentStatement AS BasicAddress?
    PRIVATE _restartStatement AS BasicAddress?
    PRIVATE _currentParser AS BasicParser?
    PRIVATE _pendingEdit AS BasicEditRequest?
    PRIVATE _direct := List<BasicToken>{} AS List<BasicToken>
    PRIVATE INITONLY _dataCursor AS BasicDataCursor
    PRIVATE _stopped AS LOGIC
    PRIVATE _lineNumber := -1 AS INT
    PRIVATE _destination AS BasicAddress?
    PRIVATE _continuation AS BasicAddress?
    PRIVATE _traceEnabled AS LOGIC
    PRIVATE _skipEventCheckpoint AS LOGIC
    PRIVATE _disposed AS LOGIC
    PRIVATE _ownsBellHandler AS LOGIC
    PUBLIC PROPERTY ExitRequested AS LOGIC AUTO GET PRIVATE SET
    INTERNAL PROPERTY HostExitCode AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY PeripheralInput AS BasicPeripheralInput => _runtime:Peripherals:Input
    PUBLIC PROPERTY CodePage AS BasicCodePage => _runtime:CodePage
    PUBLIC PROPERTY LastMachineDiagnostic AS STRING? => _runtime:Machine:LastDiagnostic

    PUBLIC METHOD CanTrapBreak(modifiers AS BYTE) AS LOGIC
        RETURN !_runtime:DirectMode .AND. _runtime:Events:CanTrapBreak(modifiers)
    END METHOD

    PUBLIC CONSTRUCTOR(output AS TextWriter)
        SELF(TextReader.Null,output)
    END CONSTRUCTOR

    PUBLIC METHOD Dispose() AS VOID
        IF _disposed
            RETURN
        ENDIF
        _disposed := TRUE
        TRY
            _runtime:Files:CloseAll()
        FINALLY
            TRY
                _runtime:Machine:Dispose()
            FINALLY
                IF _ownsBellHandler
                    _terminal:BellHandler := NULL
                ENDIF
                _terminal:Keyboard:TrapKey := NULL
                _runtime:Peripherals:Dispose()
            END TRY
        END TRY
    END METHOD

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        SELF(BasicTextTerminal{input,output})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal)
        SELF(terminal,BasicPrinters{NULL,terminal:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters)
        SELF(terminal,printers,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters, doubleMath AS LOGIC)
        SELF(terminal,printers,doubleMath,BasicSessionOptions{codePage := terminal:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(terminal AS BasicTextTerminal, printers AS BasicPrinters, doubleMath AS LOGIC, options AS BasicSessionOptions)
        _program := BasicProgram{options:CodePage}
        _variables := BasicVariables{options}
        _dataCursor := BasicDataCursor{options:ProgramOrigin}
        _terminal := terminal
        _runtime := BasicRuntime{_variables,terminal,printers}
        _runtime:Program := _program
        _runtime:Numeric:DoubleMath := doubleMath
        _terminal:AttachPrinters(printers)
        IF _terminal:BellHandler == NULL
            _ownsBellHandler := TRUE
            _terminal:BellHandler := { => _runtime:Peripherals:Sound:RingBell() }
        ENDIF
    END CONSTRUCTOR

    PUBLIC METHOD SubmitLine(source AS STRING, cancellation AS CancellationToken) AS LOGIC
        ObjectDisposedException.ThrowIf(_disposed,SELF)
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            IF _autoLine >= 0
                AcceptAutoLine(source)
                RETURN TRUE
            ENDIF
            IF TryEditProgram(source,FALSE,OUT NULL)
                RETURN TRUE
            ENDIF
            IF CodePage:Encode(source):Length > BasicLexer.SourceLimit
                THROW BasicRuntimeException{23}
            ENDIF
            _direct := BasicProgramTokens.FromSource(source,_runtime:Numeric,CodePage):Tokens
            ExecuteFrom(BasicAddress{-1,0},cancellation)
            FinishPrinterReady()
            RETURN TRUE
        CATCH ex AS BasicRuntimeException
            CancelAuto()
            FinishUnhandledError(ex)
        CATCH ex AS IOException
            CancelAuto()
            FinishUnhandledError(FileError(ex))
        CATCH ex AS UnauthorizedAccessException
            CancelAuto()
            FinishUnhandledError(FileError(ex))
        CATCH AS OperationCanceledException
            CancelAuto()
            InterruptExecution()
        CATCH AS BasicHostInputEndedException
            AbortHostExecution()
        FINALLY
            _lineNumber := -1
            _runtime:DirectMode := TRUE
            _currentStatement := NULL
            _restartStatement := NULL
            _currentParser := NULL
            _terminal:PublishSnapshot(TRUE)
        END TRY
        FinishPrinterAfterError()
        RETURN FALSE
    END METHOD

    PUBLIC METHOD RunFile(filename AS STRING, cancellation AS CancellationToken) AS LOGIC
        ObjectDisposedException.ThrowIf(_disposed,SELF)
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            ApplyProgramTransition(LoadProgramFile(filename,cancellation),BasicProgramTransition.RunProgram)
            IF _destination != NULL
                ExecuteFrom(_destination,cancellation)
            ENDIF
            FinishPrinterReady()
            RETURN TRUE
        CATCH ex AS BasicRuntimeException
            FinishUnhandledError(ex)
        CATCH ex AS IOException
            FinishUnhandledError(FileError(ex))
        CATCH ex AS UnauthorizedAccessException
            FinishUnhandledError(FileError(ex))
        CATCH AS OperationCanceledException
            InterruptExecution()
        CATCH AS BasicHostInputEndedException
            AbortHostExecution()
        FINALLY
            _lineNumber := -1
            _runtime:DirectMode := TRUE
            _currentStatement := NULL
            _restartStatement := NULL
            _currentParser := NULL
            _terminal:PublishSnapshot(TRUE)
        END TRY
        FinishPrinterAfterError()
        RETURN FALSE
    END METHOD

    INTERNAL METHOD InterruptExecution() AS VOID
        IF _terminal:HasRedirectedOutput
            ReportError("Break")
            AbortHostExecution()
            RETURN
        ENDIF
        _runtime:Peripherals:Sound:Stop()
        // BIMISC ENDCON preserves the stored line and statement for CONT.
        IF _restartStatement != NULL
            RememberContinuation(_restartStatement)
            ReportError("Break")
        ENDIF
    END METHOD

    PRIVATE METHOD AbortHostExecution() AS VOID
        ExitRequested := TRUE
        HostExitCode := 1
        CancelAuto()
        _continuation := NULL
        _pendingEdit := NULL
        _runtime:Peripherals:Sound:Stop()
        TRY
            _runtime:Files:CloseAll()
        CATCH ex AS Exception WHEN ex IS BasicRuntimeException .OR. ex IS IOException .OR. ex IS UnauthorizedAccessException
            ReportError(FileError(ex):Message)
        END TRY
    END METHOD

    PRIVATE METHOD ClearExecution(preserveFiles := FALSE AS LOGIC) AS VOID
        IF !preserveFiles
            _runtime:Files:CloseAll()
        ENDIF
        _variables:Clear()
        _runtime:ClearLanguageState()
        _dataCursor:Reset()
        _continuation := NULL
        _skipEventCheckpoint := FALSE
    END METHOD

    PRIVATE METHOD TryEditProgram(source AS STRING, automatic AS LOGIC, emptyBody OUT LOGIC) AS LOGIC
        emptyBody := FALSE
        IF !BasicProgram.IsNumberedLine(source)
            RETURN FALSE
        ENDIF
        RefreshProgram(NULL)
        VAR replacement := _program:CopyProgram()
        TRY
            replacement:TryEdit(source,_runtime:Numeric,automatic,OUT emptyBody)
        CATCH AS BasicRuntimeException
            _program:LastLineNumber := replacement:LastLineNumber
            THROW
        END TRY
        IF automatic .AND. emptyBody
            // An empty AUTO entry advances DOT without replacing the
            // installed program or its guest image.
            _program:LastLineNumber := replacement:LastLineNumber
        ELSE
            ReplaceEditedProgram(replacement)
        ENDIF
        RETURN TRUE
    END METHOD

    PRIVATE METHOD ReplaceEditedProgram(replacement AS BasicProgram) AS VOID
        VAR prepared := _variables:Memory:PrepareProgram(replacement,FALSE)
        _runtime:Files:CloseAll()
        _variables:Memory:InstallPrepared(prepared,FALSE)
        AcceptProgram(replacement)
        ClearExecution(TRUE)
    END METHOD

    PRIVATE METHOD AcceptProgram(replacement AS BasicProgram) AS VOID
        _program := replacement
        _runtime:Program := replacement
        _runtime:GuestMemory:AcceptProgram()
        _runtime:ProgramProtected := replacement:IsProtected
    END METHOD

    PRIVATE METHOD ReportError(message AS STRING, reportedLine := -2 AS INT) AS VOID
        VAR reported := IIF(reportedLine == -2,_lineNumber,reportedLine)
        IF reported >= 0
            message += " in "+reported:ToString(CultureInfo.InvariantCulture)
        ENDIF
        _terminal:WriteDiagnostic(message,_terminal:StandardOutput:Column != 0)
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
            _restartStatement := address
            _terminal:WaitUntilReady(cancellation)
            TRY
                IF _traceEnabled .AND. address:EntersLine
                    WriteText("["+address:LineNumber:ToString(CultureInfo.InvariantCulture)+"]")
                ENDIF
                Execute(address,cancellation)
            CATCH ex AS BasicRuntimeException
                IF !TrapError(ex)
                    THROW
                ENDIF
            CATCH ex AS IOException
                VAR basicError := FileError(ex)
                IF !TrapError(basicError)
                    THROW basicError
                ENDIF
            CATCH ex AS UnauthorizedAccessException
                VAR basicError := FileError(ex)
                IF !TrapError(basicError)
                    THROW basicError
                ENDIF
            FINALLY
                _variables:ReleaseTemporaries()
            END TRY
            address := _destination ?? FollowingLine(address:LineNumber)
        ENDDO
        IF !_stopped .AND. !ExitRequested .AND. _lineNumber >= 0
            VAR ending := BasicAddress{_lineNumber,TokensAt(BasicAddress{_lineNumber,0}):Count}
            _restartStatement := ending
            IF _runtime:Errors:ActiveFault != NULL
                THROW BasicRuntimeException{19}
            ENDIF
            RememberContinuation(ending)
        ENDIF
    END METHOD

    PRIVATE METHOD Execute(entryPoint AS BasicAddress, cancellation AS CancellationToken) AS VOID
        VAR tokens := TokensAt(entryPoint)
        VAR nextItemsToSkip := entryPoint:NextItemsToSkip
        VAR parser := BasicParser{tokens,_runtime,entryPoint:TokenIndex,cancellation}
        parser:ProgramBodyAddress := _variables:Memory:BodyAddress(_lineNumber)
        _currentParser := parser
        IF entryPoint:ChecksTerminator
            ValidateStatementCompletion(parser)
        ENDIF
        LOCAL inlineBranch := FALSE AS LOGIC
        DO WHILE parser:Position < tokens:Count .AND. !_stopped .AND. _destination == NULL .AND. !ExitRequested
            IF parser:Match(":")
                inlineBranch := FALSE
                LOOP
            ENDIF
            VAR statementStart := parser:Position
            _currentStatement := BasicAddress{_lineNumber,statementStart,nextItemsToSkip}
            VAR checkpoint := !inlineBranch
            IF checkpoint
                _restartStatement := _currentStatement
            ENDIF
            inlineBranch := FALSE
            _terminal:PublishSnapshot(FALSE)
            _terminal:WaitUntilReady(cancellation)
            IF checkpoint .AND. _lineNumber >= 0
                IF _skipEventCheckpoint
                    _skipEventCheckpoint := FALSE
                ELSEIF DispatchEvent(cancellation)
                    RETURN
                ENDIF
            ENDIF
            VAR keyword := IIF(parser:PeekKind() == BasicTokenKind.Identifier,"",parser:Peek())
            SWITCH keyword
            CASE "OPEN"
                parser:Take()
                ExecuteOpen(parser)
            CASE "CLOSE"
                parser:Take()
                ExecuteClose(parser)
            CASE "RESET"
                parser:Take()
                RequireEnd(parser)
                _runtime:Files:CloseAll()
            CASE "FIELD"
                parser:Take()
                ExecuteField(parser)
            CASE "LOCK"
            CASE "UNLOCK"
                parser:Take()
                ExecuteFileLock(parser,keyword == "LOCK")
            CASE "FILES"
            CASE "CHDIR"
            CASE "MKDIR"
            CASE "RMDIR"
            CASE "KILL"
            CASE "NAME"
            CASE "ENVIRON"
            CASE "SHELL"
                parser:Take()
                ExecuteDosCommand(keyword,parser,cancellation)
            CASE "WRITE"
                parser:Take()
                BasicOutputFormatter.Write(parser,ReadOutputDevice(parser))
            CASE "KEY"
                parser:Take()
                ExecuteKeyCommand(parser,cancellation)
            CASE "PRINT"
                parser:Take()
                BasicOutputFormatter.Print(parser,ReadOutputDevice(parser))
            CASE "LPRINT"
                parser:Take()
                _runtime:DosErrors:Begin(BasicFileSpec{BasicFileDevice.Printer1})
                BasicOutputFormatter.Print(parser,_runtime:Printers:GetPort(1))
            CASE "LCOPY"
                parser:Take()
                ExecuteLcopy(parser)
            CASE "BEEP"
                parser:Take()
                _runtime:Peripherals:Sound:Beep(cancellation)
                RequireEnd(parser)
            CASE "SOUND"
                parser:Take()
                VAR frequency := ReadInteger(parser)
                parser:Require(",")
                VAR duration := parser:Expression(1):AsMbf(24,parser:NumericContext)
                RequireEnd(parser)
                _runtime:Peripherals:Sound:Sound(frequency,duration,cancellation)
            CASE "PLAY"
                parser:Take()
                IF IsTrapSwitch(parser:Peek())
                    _runtime:Events:SetSwitch(BasicEventTable.PlaySlot,ReadTrapSwitch(parser))
                ELSE
                    VAR music := parser:Expression(1):StringValue()
                    // MACLNG executes the macro before returning to NEWSTT.
                    _runtime:Peripherals:Music:Play(music,_runtime,cancellation)
                ENDIF
            CASE "IOCTL"
                parser:Take()
                VAR controlFile := _runtime:Files:GetFile(ReadFileNumber(parser))
                parser:Require(",")
                VAR controlString := parser:Expression(1):StringValue()
                RequireEnd(parser)
                controlFile:SendControl(controlString,cancellation)
            CASE "MOTOR"
                parser:Take()
                IF !AtEnd(parser)
                    ReadByteArgument(parser)
                ENDIF
                RequireEnd(parser)
            CASE "PEN"
                parser:Take()
                ExecutePenSwitch(parser)
            CASE "STRIG"
                parser:Take()
                ExecuteStrigSwitch(parser)
            CASE "COM"
                parser:Take()
                ExecuteComSwitch(parser)
            CASE "TIMER"
                parser:Take()
                _runtime:Events:SetSwitch(BasicEventTable.TimerSlot,ReadTrapSwitch(parser))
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
                IF parser:Peek() == "(" .OR. parser:Peek() == "STEP"
                    ExecuteGraphicsCommand(parser,keyword,cancellation)
                ELSE
                    ExecuteRecordTransfer(parser,keyword == "PUT")
                ENDIF
            CASE "INPUT"
                parser:Take()
                IF parser:Match("#")
                    ReadFileInput(parser,FALSE,cancellation)
                ELSE
                    ReadConsoleInput(parser,FALSE,cancellation)
                ENDIF
            CASE "LINE"
                parser:Take()
                IF parser:Match("INPUT")
                    IF parser:Match("#")
                        ReadFileInput(parser,TRUE,cancellation)
                    ELSE
                        ReadConsoleInput(parser,TRUE,cancellation)
                    ENDIF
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
            CASE "COMMON"
                parser:Take()
                SkipCommonStatement(parser)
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
                ELSEIF parser:Match("USR")
                    DefineMachineFunction(parser)
                ELSE
                    DefineFunction(parser)
                ENDIF
            CASE "CALL"
            CASE "CALLS"
                parser:Take()
                ExecuteMachineCall(parser,keyword == "CALLS")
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
            CASE "DATE$"
            CASE "TIME$"
                parser:Take()
                parser:Require("=")
                VAR clockText := parser:Expression(1):StringValue()
                // GWSTS DATES/TIMES set the clock after parsing the value.
                IF keyword == "DATE$"
                    _runtime:Peripherals:Clock:SetDate(clockText)
                ELSE
                    _runtime:Peripherals:Clock:SetTime(clockText)
                ENDIF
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
                _variables:Swap(left,{ =>
                    parser:Require(",")
                    RETURN parser:ReadReference()
                })
            CASE "READ"
                parser:Take()
                ReadData(parser)
            CASE "RESTORE"
                parser:Take()
                RestoreData(parser)
            CASE "IF"
                parser:Take()
                Conditional(parser)
                // GWMAIN IFS dispatches through GONE2 without updating
                // SAVTXT until the next colon-delimited statement.
                inlineBranch := TRUE
                LOOP
            CASE "RUN"
            CASE "LOAD"
            CASE "SAVE"
            CASE "MERGE"
            CASE "CHAIN"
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
                JumpLine(ReadJumpTarget(parser))
                RETURN
            CASE "GOSUB"
                parser:Take()
                Gosub(parser)
                RETURN
            CASE "RETURN"
                parser:Take()
                VAR address := _runtime:ExecutionStack:PopReturn()
                IF !AtEnd(parser)
                    JumpLine(ReadJumpTarget(parser))
                ELSE
                    _destination := address
                ENDIF
                RETURN
            CASE "ON"
                parser:Take()
                IF parser:Match("ERROR")
                    OnError(parser)
                ELSEIF !ExecuteOnEvent(parser)
                    CalculatedJump(parser)
                ENDIF
            CASE "ERROR"
                parser:Take()
                // GWMAIN ERRORS checks GETBYT's range before checking the
                // terminator, then rejects zero or raises the requested error.
                VAR code := ReadByteArgument(parser)
                RequireEnd(parser)
                IF code == 0
                    THROW BasicRuntimeException{5}
                ENDIF
                // ERROR 7 uses the ordinary ERROR entry, unlike OMERR.
                THROW BasicRuntimeException{code,-2,FALSE}
            CASE "RESUME"
                parser:Take()
                ResumeError(parser)
            CASE "FOR"
                parser:Take()
                BeginFor(parser,cancellation)
            CASE "NEXT"
                parser:Take()
                NextFor(parser,nextItemsToSkip)
                nextItemsToSkip := 0
            CASE "WHILE"
                parser:Take()
                BeginWhile(parser,statementStart,cancellation)
            CASE "WEND"
                parser:Take()
                EndWhile(parser,statementStart,cancellation)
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
                StopExecution(parser,keyword == "STOP")
                RETURN
            CASE "CONT"
                parser:Take()
                ContinueExecution()
                RETURN
            CASE "SYSTEM"
                parser:Take()
                RequireEnd(parser)
                _runtime:Files:CloseAll()
                SELF:ExitRequested := TRUE
                RETURN
            OTHERWISE
                AssignValue(parser)
            END SWITCH
            _variables:ReleaseTemporaries()
            IF _destination == NULL
                ValidateStatementCompletion(parser)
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
        // GWMAIN LETCN2/COPNUM stores the result before NEWSTT checks
        // the statement terminator.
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
