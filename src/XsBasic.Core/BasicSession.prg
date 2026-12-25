USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Linq
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicSession
    PRIVATE _program := BasicProgram{} AS BasicProgram
    PRIVATE INITONLY _variables := BasicVariables{} AS BasicVariables
    PRIVATE INITONLY _output AS TextWriter
    PRIVATE _column AS INT
    PRIVATE _stopped AS LOGIC
    PRIVATE _running AS LOGIC
    PRIVATE _lineNumber := -1 AS INT
    PRIVATE _jump := -1 AS INT
    PRIVATE _offset AS INT
    PRIVATE INITONLY _returns := Stack<ValueTuple<INT,INT>>{} AS Stack<ValueTuple<INT,INT>>
    PUBLIC PROPERTY ExitRequested AS LOGIC AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(output AS TextWriter)
        _output := output
    END CONSTRUCTOR

    PUBLIC METHOD SubmitLine(source AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            IF _program:TryEdit(source)
                RETURN TRUE
            ENDIF
            _lineNumber := -1
            _stopped := FALSE
            _jump := -1
            _offset := 0
            Execute(BasicLexer.Tokenize(source),0,cancellation)
            IF _jump >= 0 .AND. !_stopped
                RunAt(_jump,FALSE,cancellation)
            ENDIF
            RETURN TRUE
        CATCH ex AS InvalidOperationException
            ReportError(ex:Message)
        CATCH ex AS IOException
            ReportError(IIF(ex IS FileNotFoundException,"File not found",ex:Message))
        CATCH AS OperationCanceledException
            ReportError("Break")
        FINALLY
            _running := FALSE
            _lineNumber := -1
        END TRY
        RETURN FALSE
    END METHOD

    PUBLIC METHOD RunFile(path AS STRING, cancellation AS CancellationToken) AS LOGIC
        TRY
            _program := BasicProgramCodec.Load(path)
            RunAt(-1,TRUE,cancellation)
            RETURN TRUE
        CATCH ex AS InvalidOperationException
            ReportError(ex:Message)
        CATCH ex AS IOException
            ReportError(IIF(ex IS FileNotFoundException,"File not found",ex:Message))
        CATCH AS OperationCanceledException
            ReportError("Break")
        FINALLY
            _running := FALSE
            _lineNumber := -1
        END TRY
        RETURN FALSE
    END METHOD

    PRIVATE METHOD ReportError(message AS STRING) AS VOID
        IF _column != 0
            NewLine()
        ENDIF
        WriteText(message)
        IF _lineNumber >= 0
            WriteText(" in "+_lineNumber:ToString(CultureInfo.InvariantCulture))
        ENDIF
        NewLine()
    END METHOD

    PRIVATE METHOD WriteText(s AS STRING) AS VOID
        _output:Write(s)
        _column += s:Length
    END METHOD

    PRIVATE METHOD NewLine() AS VOID
        _output:WriteLine()
        _column := 0
    END METHOD

    PRIVATE METHOD RunAt(first AS INT, reset AS LOGIC, cancellation AS CancellationToken) AS VOID
        IF reset
            _variables:Clear()
            _returns:Clear()
        ENDIF
        VAR activeProgram := _program
        VAR lines := activeProgram:Lines:ToArray()
        VAR index := 0
        IF first >= 0
            index := FindLine(lines,first)
        ENDIF
        _running := TRUE
        _stopped := FALSE
        _offset := 0
        DO WHILE index < lines:Length .AND. !_stopped .AND. !ExitRequested
            cancellation.ThrowIfCancellationRequested()
            _lineNumber := lines[index]:Key
            _jump := -1
            VAR start := _offset
            _offset := 0
            Execute(BasicLexer.Tokenize(lines[index]:Value),start,cancellation)
            IF _jump >= 0
                index := FindLine(lines,_jump)
            ELSE
                index++
            ENDIF
        ENDDO
        _running := FALSE
        _lineNumber := -1
    END METHOD

    PRIVATE STATIC METHOD FindLine(lines AS KeyValuePair<INT,STRING>[], number AS INT) AS INT
        FOR VAR index := 0 UPTO lines:Length-1
            IF lines[index]:Key == number
                RETURN index
            ENDIF
        NEXT
        THROW InvalidOperationException{"Undefined line number"}
    END METHOD

    PRIVATE METHOD Execute(tokens AS List<BasicToken>, start AS INT, cancellation AS CancellationToken) AS VOID
        VAR parser := BasicParser{tokens,_variables,start}
        DO WHILE parser:Position < tokens:Count .AND. !_stopped .AND. _jump < 0 .AND. !ExitRequested
            cancellation.ThrowIfCancellationRequested()
            IF parser:Match(":")
                LOOP
            ENDIF
            VAR keyword := parser:Peek()
            SWITCH keyword
            CASE "PRINT"
            CASE "?"
                parser:Take()
                PrintValues(parser)
            CASE "REM"
            CASE "'"
                RETURN
            CASE "LET"
                parser:Take()
                AssignValue(parser)
            CASE "RUN"
                parser:Take()
                LOCAL first := -1 AS INT
                IF !AtEnd(parser)
                    IF parser:Peek():StartsWith(e"\"")
                        _program := BasicProgramCodec.Load(FilePath(parser:Expression(1):Text))
                    ELSE
                        first := ReadLineNumber(parser)
                    ENDIF
                ENDIF
                IF _running
                    _variables:Clear()
                    _returns:Clear()
                    IF first < 0
                        first := _program:Lines:First():Key
                    ENDIF
                    _jump := first
                ELSE
                    RunAt(first,TRUE,cancellation)
                ENDIF
                RETURN
            CASE "GOTO"
                parser:Take()
                _jump := ReadLineNumber(parser)
                RETURN
            CASE "GOSUB"
                parser:Take()
                _jump := ReadLineNumber(parser)
                IF !_running
                    THROW InvalidOperationException{"Illegal direct"}
                ENDIF
                _returns:Push(ValueTuple<INT,INT>{_lineNumber,parser:Position})
                RETURN
            CASE "RETURN"
                parser:Take()
                IF _returns:Count == 0
                    THROW InvalidOperationException{"RETURN without GOSUB"}
                ENDIF
                VAR address := _returns:Pop()
                _jump := address:Item1
                _offset := address:Item2
                RETURN
            CASE "LIST"
                parser:Take()
                ListProgram(parser)
                _stopped := TRUE
                RETURN
            CASE "NEW"
                parser:Take()
                RequireEnd(parser)
                _program:Clear()
                _variables:Clear()
                _stopped := TRUE
                RETURN
            CASE "CLEAR"
                parser:Take()
                _variables:Clear()
                _returns:Clear()
            CASE "LOAD"
                parser:Take()
                _program := BasicProgramCodec.Load(FilePath(parser:Expression(1):Text))
                _variables:Clear()
                _stopped := TRUE
                RETURN
            CASE "SAVE"
                parser:Take()
                VAR path := FilePath(parser:Expression(1):Text)
                IF !parser:Match(",") .OR. !parser:Match("A")
                    THROW InvalidOperationException{"Unsupported program file format"}
                ENDIF
                RequireEnd(parser)
                BasicProgramCodec.SaveAscii(_program,path)
            CASE "END"
                parser:Take()
                RequireEnd(parser)
                _stopped := TRUE
                RETURN
            CASE "SYSTEM"
                parser:Take()
                RequireEnd(parser)
                SELF:ExitRequested := TRUE
                RETURN
            OTHERWISE
                AssignValue(parser)
            END SWITCH
            IF !AtEnd(parser)
                THROW InvalidOperationException{"Syntax error"}
            ENDIF
        ENDDO
    END METHOD

    PRIVATE METHOD AssignValue(parser AS BasicParser) AS VOID
        VAR kind := parser:PeekKind()
        VAR name := parser:Take()
        IF kind != BasicTokenKind.Identifier
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        parser:Require("=")
        VAR result := parser:Expression(1)
        RequireEnd(parser)
        _variables:SetValue(name,result)
    END METHOD

    PRIVATE METHOD PrintValues(parser AS BasicParser) AS VOID
        LOCAL trailing := FALSE AS LOGIC
        DO WHILE !AtEnd(parser)
            IF parser:Match(";")
                trailing := TRUE
            ELSEIF parser:Match(",")
                VAR spaces := 14 - (_column % 14)
                WriteText(String{' ',spaces})
                trailing := TRUE
            ELSE
                WriteText(parser:Expression(1):Format())
                trailing := FALSE
            ENDIF
        ENDDO
        IF !trailing
            NewLine()
        ENDIF
    END METHOD

    PRIVATE METHOD ListProgram(parser AS BasicParser) AS VOID
        LOCAL low := 0 AS INT
        LOCAL high := 65529 AS INT
        IF !AtEnd(parser)
            IF !parser:Match("-")
                low := ReadLineNumber(parser)
                IF !parser:Match("-")
                    high := low
                ELSEIF !AtEnd(parser)
                    high := ReadLineNumber(parser)
                ENDIF
            ELSEIF !AtEnd(parser)
                high := ReadLineNumber(parser)
            ENDIF
        ENDIF
        FOREACH entry AS KeyValuePair<INT,STRING> IN _program:Lines
            IF entry:Key >= low .AND. entry:Key <= high
                WriteText(entry:Key:ToString(CultureInfo.InvariantCulture)+" "+entry:Value)
                NewLine()
            ENDIF
        NEXT
    END METHOD

    PRIVATE STATIC METHOD ReadLineNumber(parser AS BasicParser) AS INT
        IF !Int32.TryParse(parser:Take(), NumberStyles.None, CultureInfo.InvariantCulture, OUT VAR number) .OR. number > 65529
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        RETURN number
    END METHOD

    PRIVATE STATIC METHOD AtEnd(parser AS BasicParser) AS LOGIC
        RETURN parser:Peek() == "" .OR. parser:Peek() == ":"
    END METHOD

    PRIVATE STATIC METHOD RequireEnd(parser AS BasicParser) AS VOID
        IF !AtEnd(parser)
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD FilePath(path AS STRING) AS STRING
        IF String.IsNullOrEmpty(path)
            THROW InvalidOperationException{"Bad file name"}
        ENDIF
        RETURN IIF(System.IO.Path.HasExtension(path),path,path+".BAS")
    END METHOD
END CLASS
