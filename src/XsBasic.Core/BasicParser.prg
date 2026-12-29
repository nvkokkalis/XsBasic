USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicParser
    PUBLIC PROPERTY Tokens AS List<BasicToken> AUTO GET
    PUBLIC PROPERTY Position AS INT AUTO GET SET
    PRIVATE INITONLY vars AS BasicVariables
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE INITONLY _parameters AS IReadOnlyDictionary<STRING,BasicValue>?
    PRIVATE INITONLY _cancellation AS CancellationToken
    INTERNAL PROPERTY ProgramBodyAddress AS INT AUTO GET SET := -1
    INTERNAL PROPERTY NumericContext AS BasicNumericContext => _runtime:Numeric
    INTERNAL PROPERTY CodePage AS BasicCodePage => _runtime:CodePage
    INTERNAL PROPERTY Cancellation AS CancellationToken => _cancellation
    PUBLIC CONSTRUCTOR(tokens AS List<BasicToken>, vars AS BasicVariables, position AS INT)
        SELF(tokens,BasicRuntime{vars},position)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(tokens AS List<BasicToken>, runtime AS BasicRuntime, position AS INT)
        SELF(tokens,runtime,position,NULL,CancellationToken.None)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(tokens AS List<BasicToken>, runtime AS BasicRuntime, position AS INT, cancellation AS CancellationToken)
        SELF(tokens,runtime,position,NULL,cancellation)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(tokens AS List<BasicToken>, runtime AS BasicRuntime, position AS INT, parameters AS IReadOnlyDictionary<STRING,BasicValue>?)
        SELF(tokens,runtime,position,parameters,CancellationToken.None)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(tokens AS List<BasicToken>, runtime AS BasicRuntime, position AS INT, parameters AS IReadOnlyDictionary<STRING,BasicValue>?, cancellation AS CancellationToken)
        SELF:_parameters := parameters
        SELF:Tokens := tokens
        SELF:_runtime := runtime
        SELF:vars := runtime:Variables
        SELF:Position := position
        _cancellation := cancellation
    END CONSTRUCTOR
    PUBLIC METHOD Peek() AS STRING
        RETURN IIF(Position < Tokens:Count, Tokens[Position]:Text:ToUpperInvariant(), "")
    END METHOD
    PUBLIC METHOD PeekKind() AS BasicTokenKind
        RETURN IIF(Position < Tokens:Count,Tokens[Position]:Kind,BasicTokenKind.Unknown)
    END METHOD
    PUBLIC METHOD AtStatementEnd() AS LOGIC
        // CRUNCH inserts a hidden colon before an apostrophe remark. The
        // canonical execution projection recognizes the same boundary.
        RETURN Position >= Tokens:Count .OR. IsStatementBoundary(Tokens[Position])
    END METHOD

    INTERNAL STATIC METHOD IsStatementBoundary(token AS BasicToken) AS LOGIC
        RETURN (token:Kind == BasicTokenKind.Separator .AND. token:Text == ":") .OR.;
            (token:Kind == BasicTokenKind.Keyword .AND. (token:Text == "ELSE" .OR. token:Text == "'"))
    END METHOD
    PUBLIC METHOD Take() AS STRING
        IF Position >= Tokens:Count
            THROW BasicRuntimeException{"Missing operand"}
        ENDIF
        VAR s := Tokens[Position]:Text
        Position++
        RETURN s
    END METHOD
    PUBLIC METHOD Match(s AS STRING) AS LOGIC
        IF Peek() == s
            Position++
            RETURN TRUE
        ENDIF
        RETURN FALSE
    END METHOD
    PUBLIC METHOD Require(s AS STRING) AS VOID
        IF !Match(s)
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
    END METHOD
    PUBLIC METHOD ReadReference() AS BasicVariableReference
        IF PeekKind() != BasicTokenKind.Identifier
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        RETURN ReferenceAfterName(Take())
    END METHOD

    PRIVATE METHOD ReferenceAfterName(name AS STRING) AS BasicVariableReference
        VAR indices := List<INT>{}
        IF Match("(") .OR. Match("[")
            REPEAT
                indices:Add(BasicArithmetic.IntegerValue(Expression(1)))
            UNTIL !Match(",")
            IF !Match(")")
                Require("]")
            ENDIF
        ENDIF
        RETURN BasicVariableReference{name,indices:ToArray()}
    END METHOD
    PRIVATE METHOD UserFunction() AS BasicValue
        IF PeekKind() != BasicTokenKind.Identifier
            THROW BasicRuntimeException{2}
        ENDIF
        VAR name := Take()
        RETURN _runtime:InvokeFunction(name,SELF,_cancellation)
    END METHOD

    INTERNAL METHOD ReadUsrIndex() AS INT
        IF PeekKind() == BasicTokenKind.NumberLiteral
            VAR spelling := Take()
            IF !Int32.TryParse(spelling,NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR index) .OR. index > 9
                THROW BasicRuntimeException{2}
            ENDIF
            RETURN index
        ENDIF
        RETURN 0
    END METHOD

    INTERNAL METHOD FinishFunction(arguments AS List<BasicValue>, result AS BasicValue) AS BasicValue
        RETURN vars:FinishResult(result,arguments)
    END METHOD

    INTERNAL METHOD ReleaseTemporary(value AS BasicValue) AS VOID
        vars:ReleaseTemporary(value)
    END METHOD
    PRIVATE STATIC METHOD Precedence(op AS STRING) AS INT
        SWITCH op
        CASE "IMP"
            RETURN 1
        CASE "EQV"
            RETURN 2
        CASE "XOR"
            RETURN 3
        CASE "OR"
            RETURN 4
        CASE "AND"
            RETURN 5
        CASE "="
        CASE "<>"
        CASE "><"
        CASE "<"
        CASE ">"
        CASE "<="
        CASE "=<"
        CASE ">="
        CASE "=>"
            RETURN 7
        CASE "+"
        CASE "-"
            RETURN 8
        CASE "MOD"
            RETURN 9
        CASE "\"
            RETURN 10
        CASE "*"
        CASE "/"
            RETURN 11
        CASE "^"
            RETURN 13
        END SWITCH
        RETURN 0
    END METHOD
    PUBLIC METHOD Expression(minimum AS INT) AS BasicValue
        // GWEVAL LPOPER checks stack space during recursive evaluation.
        _runtime:EnterStack(10)
        TRY
            RETURN EvaluateExpression(minimum)
        FINALLY
            _runtime:LeaveStack(10)
        END TRY
    END METHOD

    PRIVATE METHOD EvaluateExpression(minimum AS INT) AS BasicValue
        // EVAL ignores each unary plus without starting a nested expression.
        DO WHILE Match("+")
            NOP
        ENDDO
        // GWEVAL EVAL tests CHRGTR's end-of-statement flag before
        // attempting to recognize an operand.
        IF AtStatementEnd()
            THROW BasicRuntimeException{22}
        ENDIF
        LOCAL left AS BasicValue
        VAR kind := PeekKind()
        VAR literal := IIF(Position < Tokens:Count,Tokens[Position]:LiteralValue,NULL)
        VAR encodedOffset := IIF(Position < Tokens:Count,Tokens[Position]:EncodedOffset,-1)
        VAR s := Take()
        IF s == "("
            left := Expression(1)
            Require(")")
        ELSEIF s == "-"
            left := BasicArithmetic.Unary(s,Expression(12))
        ELSEIF s == "NOT"
            left := BasicArithmetic.Unary(s,Expression(6))
        ELSEIF kind == BasicTokenKind.StringLiteral
            VAR address := IIF(ProgramBodyAddress >= 0 .AND. encodedOffset >= 0,ProgramBodyAddress+encodedOffset+1,-1)
            left := BasicValue{s:Substring(1):TrimEnd('"'),address}
        ELSEIF kind == BasicTokenKind.NumberLiteral
            left := literal ?? BasicArithmetic.ParseLiteral(s,_runtime:Numeric)
        ELSEIF kind == BasicTokenKind.Identifier
            VAR reference := ReferenceAfterName(s)
            IF _parameters != NULL .AND. reference:Indices:Length == 0 .AND. _parameters:TryGetValue(vars:Key(reference:Name),OUT VAR parameterValue)
                left := parameterValue
            ELSE
                left := vars:GetValue(reference)
            ENDIF
        ELSEIF s == "POS"
            Require("(")
            Expression(1)
            Require(")")
            left := BasicValue{_runtime:Terminal:CursorColumn,'%'}
        ELSEIF s == "CSRLIN"
            left := BasicValue{_runtime:Terminal:CursorRow,'%'}
        ELSEIF s == "LPOS"
            Require("(")
            VAR printerNumber := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            left := BasicValue{_runtime:Printers:GetPort(printerNumber):Position,'%'}
        ELSEIF s == "INKEY$"
            left := vars:MaterializeTemporary(BasicValue{_runtime:Terminal:Inkey(_cancellation)})
        ELSEIF s == "DATE$"
            left := vars:MaterializeTemporary(BasicValue{_runtime:Peripherals:Clock:DateText})
        ELSEIF s == "TIME$"
            left := vars:MaterializeTemporary(BasicValue{_runtime:Peripherals:Clock:TimeText})
        ELSEIF s == "TIMER"
            left := _runtime:Peripherals:Clock:TimerValue()
        ELSEIF s == "PLAY"
            Require("(")
            VAR voice := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            IF voice < 0 .OR. voice > 255
                THROW BasicRuntimeException{5}
            ENDIF
            left := BasicValue{_runtime:Peripherals:Sound:QueueLength(),'%'}
        ELSEIF s == "PEN" .OR. s == "STICK" .OR. s == "STRIG"
            Require("(")
            VAR selector := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            SWITCH s
            CASE "PEN"
                left := BasicValue{_runtime:ReadPen(selector),'%'}
            CASE "STICK"
                left := BasicValue{_runtime:Peripherals:ReadStick(selector),'%'}
            CASE "STRIG"
                left := BasicValue{_runtime:ReadTrigger(selector),'%'}
            OTHERWISE
                THROW BasicRuntimeException{2}
            END SWITCH
        ELSEIF s == "INPUT$" .OR. (s == "INPUT" .AND. Match("$"))
            left := vars:MaterializeTemporary(FixedInput())
        ELSEIF s == "SCREEN"
            left := ScreenQuery()
        ELSEIF s == "POINT"
            Require("(")
            VAR argument := Expression(1)
            IF Match(",")
                VAR vertical := Expression(1)
                Require(")")
                left := BasicValue{_runtime:Terminal:Graphics:Point(argument,vertical),'%'}
            ELSE
                Require(")")
                left := _runtime:Terminal:Graphics:CurrentCoordinate(BasicArithmetic.IntegerValue(argument))
            ENDIF
        ELSEIF s == "PMAP"
            Require("(")
            VAR coordinate := Expression(1)
            Require(",")
            VAR selector := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            left := _runtime:Terminal:Graphics:MapCoordinate(coordinate,selector)
        ELSEIF s == "RND"
            LOCAL argument := BasicValue{1,'%'} AS BasicValue
            IF Match("(")
                argument := Expression(1)
                Require(")")
            ENDIF
            left := _runtime:Random:NextValue(argument,_runtime:Numeric)
        ELSEIF s == "FRE"
            Require("(")
            VAR argument := Expression(1)
            Require(")")
            vars:ReleaseTemporary(argument)
            left := BasicValue{vars:FreeMemory(argument:Kind == '$'),'!'}
        ELSEIF s == "EOF" .OR. s == "LOC" .OR. s == "LOF"
            Require("(")
            VAR fileNumber := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            IF s == "EOF" .AND. fileNumber == 0
                left := BasicValue{IIF(_runtime:Terminal:StandardInputAtEnd(_cancellation),-1,0),'%'}
            ELSE
                VAR dataFile := _runtime:Files:GetFile(fileNumber)
                SWITCH s
                CASE "EOF"
                    left := BasicValue{IIF(dataFile:AtEof(_cancellation),-1,0),'%'}
                CASE "LOC"
                    left := BasicValue{(REAL8)dataFile:Location(),IIF(dataFile:IsSerial,'%','!')}
                OTHERWISE
                    VAR length := dataFile:Length()
                    // GIOCOM COMLOF returns an integer. Retain the full
                    // count for a hosted receive buffer larger than 32767.
                    left := BasicValue{(REAL8)length,IIF(dataFile:IsSerial .AND. length <= 32767,'%','#')}
                END SWITCH
            ENDIF
        ELSEIF s == "PEEK"
            Require("(")
            VAR offset := BasicArithmetic.WordValue(Expression(1))
            Require(")")
            _runtime:RequireMemoryAccess()
            left := BasicValue{_runtime:GuestMemory:ReadByte(_runtime:GuestMemory:Segment,offset,Cancellation),'%'}
        ELSEIF s == "INP"
            Require("(")
            VAR port := BasicArithmetic.WordValue(Expression(1))
            Require(")")
            left := BasicValue{_runtime:Ports:Read(port,Cancellation),'%'}
        ELSEIF s == "VARPTR" .OR. s == "VARPTR$"
            VAR encoded := s == "VARPTR$" .OR. Match("$")
            Require("(")
            IF !encoded .AND. Match("#")
                VAR fileNumber := BasicArithmetic.IntegerValue(Expression(1))
                Require(")")
                VAR pointer := vars:Memory:Options:FilePointer(fileNumber)
                left := BasicValue{BasicValueBytes.SignedWord(pointer),'%'}
            ELSE
                VAR reference := ReadReference()
                Require(")")
                VAR pointer := vars:Pointer(reference)
                IF encoded
                    VAR key := vars:Key(reference:Name)
                    VAR bytes := BYTE[]{3}
                    bytes[0] := (BYTE)BasicValueBytes.Size(key[key:Length-1])
                    BasicValueBytes.WriteWord(bytes,1,pointer)
                    left := vars:MaterializeTemporary(BasicValue{CodePage:Decode(bytes)})
                ELSE
                    left := BasicValue{BasicValueBytes.SignedWord(pointer),'%'}
                ENDIF
            ENDIF
        ELSEIF s == "FN"
            left := UserFunction()
        ELSEIF s == "USR"
            _runtime:RequireMemoryAccess()
            VAR usrIndex := ReadUsrIndex()
            Require("(")
            VAR argument := Expression(1)
            Require(")")
            left := _runtime:Machine:InvokeUsr(usrIndex,argument,_cancellation)
        ELSEIF s == "ERR"
            left := BasicValue{_runtime:ErrorCode,'%'}
        ELSEIF s == "ERL"
            left := BasicValue{_runtime:ErrorLine,'!'}
        ELSEIF s == "ERDEV" .OR. s == "ERDEV$"
            IF s == "ERDEV$" .OR. Match("$")
                left := vars:MaterializeTemporary(BasicValue{_runtime:DosErrors:DeviceName})
            ELSE
                left := BasicValue{_runtime:DosErrors:DeviceError,'%'}
            ENDIF
        ELSEIF s == "EXTERR"
            Require("(")
            VAR selector := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            left := BasicValue{_runtime:DosErrors:Extended(selector),'%'}
        ELSEIF s == "ENVIRON$" .OR. (s == "ENVIRON" .AND. Match("$"))
            Require("(")
            VAR argument := Expression(1)
            Require(")")
            VAR result := BasicValue{_runtime:DosEnvironment:GetEntry(argument)}
            left := vars:FinishResult(result,<BasicValue>{argument})
        ELSEIF s == "IOCTL$" .OR. (s == "IOCTL" .AND. Match("$"))
            Require("(")
            Match("#")
            VAR controlFile := _runtime:Files:GetFile(BasicArithmetic.IntegerValue(Expression(1)))
            Require(")")
            left := vars:MaterializeTemporary(BasicValue{controlFile:ReceiveControl(_cancellation)})
        ELSEIF kind == BasicTokenKind.Keyword .AND. BasicFunctions.Contains(s)
            left := BasicFunctions.Evaluate(s,SELF)
        ELSE
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        DO WHILE Precedence(Peek()) >= minimum
            VAR op := Take():ToUpperInvariant()
            VAR prepared := BasicArithmetic.PrepareLeftOperand(left,op,_runtime:Numeric)
            VAR right := Expression(Precedence(op)+1)
            VAR result := BasicArithmetic.Binary(prepared,op,right,_runtime:Numeric,CodePage)
            left := vars:FinishResult(result,<BasicValue>{left,right})
        ENDDO
        RETURN left
    END METHOD

    PRIVATE METHOD ScreenQuery() AS BasicValue
        TRY
            Require("(")
            VAR row := BasicArithmetic.IntegerValue(Expression(1))
            Require(",")
            VAR column := BasicArithmetic.IntegerValue(Expression(1))
            LOCAL attribute := FALSE AS LOGIC
            IF Match(",")
                VAR flag := BasicArithmetic.IntegerValue(Expression(1))
                IF flag < 0 .OR. flag > 255
                    THROW BasicRuntimeException{5}
                ENDIF
                attribute := flag != 0
            ENDIF
            Require(")")
            RETURN BasicValue{_runtime:Terminal:QueryScreenValue(row,column,attribute),'%'}
        CATCH ex AS BasicRuntimeException
            // GWSTS SCRENF routes malformed parameter lists to FCERR.
            IF ex:Code == 2 .OR. ex:Code == 22
                THROW BasicRuntimeException{5}
            ENDIF
            THROW
        END TRY
    END METHOD

    PRIVATE METHOD FixedInput() AS BasicValue
        Require("(")
        VAR count := BasicArithmetic.IntegerValue(Expression(1))
        IF count < 1 .OR. count > 255
            THROW BasicRuntimeException{5}
        ENDIF
        IF Match(",")
            Match("#")
            VAR fileNumber := BasicArithmetic.IntegerValue(Expression(1))
            Require(")")
            RETURN BasicValue{_runtime:Files:GetFile(fileNumber):ReadFixed(count,_cancellation)}
        ENDIF
        Require(")")
        RETURN BasicValue{_runtime:Terminal:ReadFixed(count,_cancellation)}
    END METHOD
END CLASS
