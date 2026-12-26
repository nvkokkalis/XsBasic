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
    PRIVATE _dataIndex AS INT
    PRIVATE _stopped AS LOGIC
    PRIVATE _lineNumber := -1 AS INT
    PRIVATE _destination AS BasicAddress?
    PRIVATE _continuation AS BasicAddress?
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
        _terminal := terminal
        _runtime := BasicRuntime{_variables,terminal}
    END CONSTRUCTOR

    PUBLIC METHOD SubmitLine(source AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            IF _program:TryEdit(source)
                _continuation := NULL
                RETURN TRUE
            ENDIF
            _direct := BasicLexer.Tokenize(source)
            ExecuteFrom(BasicAddress{-1,0},cancellation)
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
        RETURN FALSE
    END METHOD

    PUBLIC METHOD RunFile(filename AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            _pendingEdit := NULL
            cancellation.ThrowIfCancellationRequested()
            _program := BasicProgramCodec.Load(filename)
            ClearExecution()
            VAR first := _program:Following(-1)
            IF first != NULL
                ExecuteFrom(BasicAddress{first:Number,0},cancellation)
            ENDIF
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
        _dataIndex := 0
        _returns:Clear()
        _forLoops:Clear()
        _whileLoops:Clear()
        _continuation := NULL
        ResetErrors()
    END METHOD

    PRIVATE METHOD ReportError(message AS STRING) AS VOID
        IF _terminal:Column != 0
            NewLine()
        ENDIF
        WriteText(message)
        IF _lineNumber >= 0
            WriteText(" in "+_lineNumber:ToString(CultureInfo.InvariantCulture))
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
        VAR line := _program:GetLine(address:LineNumber)
        IF line == NULL
            THROW BasicRuntimeException{"Undefined line number"}
        ENDIF
        RETURN line:Tokens
    END METHOD

    PRIVATE METHOD FollowingLine(number AS INT) AS BasicAddress?
        IF number < 0
            RETURN NULL
        ENDIF
        VAR following := _program:Following(number)
        IF following == NULL
            RETURN NULL
        ENDIF
        RETURN BasicAddress{following:Number,0}
    END METHOD

    PRIVATE METHOD JumpLine(number AS INT) AS VOID
        IF _program:GetLine(number) == NULL
            THROW BasicRuntimeException{"Undefined line number"}
        ENDIF
        _destination := BasicAddress{number,0}
    END METHOD

    PRIVATE METHOD ExecuteFrom(first AS BasicAddress, cancellation AS CancellationToken) AS VOID
        LOCAL address AS BasicAddress?
        address := first
        _stopped := FALSE
        DO WHILE address != NULL .AND. !_stopped .AND. !ExitRequested
            _lineNumber := address:LineNumber
            _destination := NULL
            _currentStatement := address
            _terminal:WaitUntilReady(cancellation)
            TRY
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
            END TRY
            address := _destination ?? FollowingLine(address:LineNumber)
        ENDDO
        IF _handlingError .AND. !_stopped .AND. !ExitRequested
            THROW BasicRuntimeException{19}
        ENDIF
    END METHOD

    PRIVATE METHOD Execute(tokens AS List<BasicToken>, start AS INT, nextItemsToSkip AS INT, cancellation AS CancellationToken) AS VOID
        VAR parser := BasicParser{tokens,_runtime,start,cancellation}
        _currentParser := parser
        DO WHILE parser:Position < tokens:Count .AND. !_stopped .AND. _destination == NULL .AND. !ExitRequested
            IF parser:Match(":")
                LOOP
            ENDIF
            VAR statementStart := parser:Position
            _currentStatement := BasicAddress{_lineNumber,statementStart,nextItemsToSkip}
            _terminal:PublishSnapshot(FALSE)
            _terminal:WaitUntilReady(cancellation)
            VAR keyword := parser:Peek()
            SWITCH keyword
            CASE "WRITE"
                parser:Take()
                WriteValues(parser)
            CASE "KEY"
                parser:Take()
                ExecuteKeyCommand(parser,cancellation)
            CASE "PRINT"
                parser:Take()
                PrintValues(parser)
            CASE "SCREEN"
            CASE "PCOPY"
            CASE "CLS"
            CASE "LOCATE"
            CASE "COLOR"
            CASE "WIDTH"
            CASE "VIEW"
                parser:Take()
                ExecuteTextCommand(parser,keyword)
            CASE "INPUT"
                parser:Take()
                ReadConsoleInput(parser,FALSE,cancellation)
            CASE "LINE"
                parser:Take()
                parser:Require("INPUT")
                ReadConsoleInput(parser,TRUE,cancellation)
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
            CASE "DEF"
                parser:Take()
                DefineFunction(parser)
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
                parser:Take()
                LOCAL first := -1 AS INT
                IF !AtEnd(parser)
                    IF parser:PeekKind() == BasicTokenKind.StringLiteral
                        _program := BasicProgramCodec.Load(FilePath(parser:Expression(1):Text))
                    ELSE
                        first := ReadLineNumber(parser)
                    ENDIF
                ENDIF
                ClearExecution()
                IF first < 0
                    VAR line := _program:Following(-1)
                    IF line == NULL
                        _stopped := TRUE
                        RETURN
                    ENDIF
                    first := line:Number
                ENDIF
                JumpLine(first)
                RETURN
            CASE "GOTO"
                parser:Take()
                JumpLine(ReadLineNumber(parser))
                RETURN
            CASE "GOSUB"
                parser:Take()
                VAR target := ReadLineNumber(parser)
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
            CASE "LIST"
                parser:Take()
                ListProgram(parser,cancellation)
                _stopped := TRUE
                RETURN
            CASE "EDIT"
                parser:Take()
                VAR target := ReadListingLineNumber(parser)
                RequireEnd(parser)
                RequestEdit(target,0,FALSE)
                _stopped := TRUE
                RETURN
            CASE "NEW"
                parser:Take()
                RequireEnd(parser)
                _program:Clear()
                ClearExecution()
                _stopped := TRUE
                RETURN
            CASE "CLEAR"
                parser:Take()
                RequireEnd(parser)
                ClearExecution()
            CASE "LOAD"
                parser:Take()
                _program := BasicProgramCodec.Load(FilePath(parser:Expression(1):Text))
                ClearExecution()
                _stopped := TRUE
                RETURN
            CASE "SAVE"
                parser:Take()
                VAR filename := FilePath(parser:Expression(1):Text)
                IF !parser:Match(",") .OR. !parser:Match("A")
                    THROW BasicRuntimeException{"Unsupported program file format"}
                ENDIF
                RequireEnd(parser)
                BasicProgramCodec.SaveAscii(_program,filename)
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
            IF _destination == NULL .AND. !AtEnd(parser)
                THROW BasicRuntimeException{"Syntax error"}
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
        parser:Require("=")
        VAR result := parser:Expression(1)
        RequireEnd(parser)
        _variables:SetValue(reference,result)
    END METHOD

    PRIVATE METHOD PrintValues(parser AS BasicParser) AS VOID
        LOCAL trailing := FALSE AS LOGIC
        DO WHILE !AtEnd(parser)
            IF parser:Match(";")
                trailing := TRUE
            ELSEIF parser:Match(",")
                VAR nextZone := _terminal:Column + 14 - (_terminal:Column % 14)
                IF nextZone >= (_terminal:Width/14)*14
                    NewLine()
                ELSE
                    WriteText(String{' ',nextZone-_terminal:Column})
                ENDIF
                trailing := TRUE
            ELSEIF parser:Peek() == "TAB" .OR. parser:Peek() == "SPC"
                VAR isTab := parser:Take() == "TAB"
                parser:Require("(")
                VAR count := Math.Max(0,BasicArithmetic.IntegerValue(parser:Expression(1)))
                parser:Require(")")
                IF isTab
                    VAR target := Math.Max(0,count-1) % _terminal:Width
                    IF target < _terminal:Column
                        NewLine()
                    ENDIF
                    count := target-_terminal:Column
                ELSE
                    count := count % _terminal:Width
                ENDIF
                WriteText(String{' ',count})
                trailing := TRUE
            ELSE
                VAR value := parser:Expression(1)
                VAR formatted := value:Format()
                // GIO86 PRINT omits the final numeric blank immediately before a comma zone.
                IF value:Kind != '$' .AND. parser:Peek() == "," .AND. (_terminal:Column+formatted:Length)%14 == 0 .AND. _terminal:Column+formatted:Length < (_terminal:Width/14)*14
                    formatted := formatted:Substring(0,formatted:Length-1)
                ENDIF
                IF _terminal:Column > 0 .AND. _terminal:Column+formatted:Length > _terminal:Width
                    NewLine()
                ENDIF
                WriteText(formatted)
                trailing := FALSE
            ENDIF
        ENDDO
        IF !trailing
            NewLine()
        ENDIF
    END METHOD

    PRIVATE METHOD ListProgram(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        LOCAL low := 0 AS INT
        LOCAL high := 65529 AS INT
        IF !AtEnd(parser)
            IF !parser:Match("-")
                low := ReadListingLineNumber(parser)
                IF !parser:Match("-")
                    high := low
                ELSEIF !AtEnd(parser)
                    high := ReadListingLineNumber(parser)
                ENDIF
            ELSEIF !AtEnd(parser)
                high := ReadListingLineNumber(parser)
            ENDIF
        ENDIF
        FOREACH entry AS BasicProgramLine IN _program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
                WriteText(ListedLine(entry))
                NewLine()
            ENDIF
        NEXT
    END METHOD

    PRIVATE STATIC METHOD ReadLineNumber(parser AS BasicParser) AS INT
        IF !Int32.TryParse(parser:Take(), NumberStyles.None, CultureInfo.InvariantCulture, OUT VAR number) .OR. number > 65529
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        RETURN number
    END METHOD

    PRIVATE STATIC METHOD AtEnd(parser AS BasicParser) AS LOGIC
        VAR text := parser:Peek()
        RETURN text == "" .OR. text == ":" .OR. text == "ELSE"
    END METHOD

    PRIVATE STATIC METHOD RequireEnd(parser AS BasicParser) AS VOID
        IF !AtEnd(parser)
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD FilePath(filename AS STRING) AS STRING
        IF String.IsNullOrEmpty(filename)
            THROW BasicRuntimeException{"Bad file name"}
        ENDIF
        RETURN IIF(Path.HasExtension(filename),filename,filename+".BAS")
    END METHOD
END CLASS
