USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD RefreshProgram(current AS BasicAddress?) AS BasicAddress?
        IF !_runtime:GuestMemory:ProgramDirty
            RETURN current
        ENDIF
        VAR projected := _variables:Memory:ProjectProgram(_program)
        VAR relocation := BasicProgramRelocation{_program,projected}
        VAR mapped := relocation:Map(current)
        _continuation := relocation:Map(_continuation)
        _resumeAddress := relocation:Map(_resumeAddress)
        _resumeNext := relocation:Map(_resumeNext)
        IF _resumeAddress == NULL
            _handlingError := FALSE
            _trappedError := NULL
        ENDIF
        IF _errorHandlerLine != 0
            VAR handler := relocation:Map(BasicAddress{_errorHandlerLine,0})
            _errorHandlerLine := IIF(handler == NULL,0,handler:LineNumber)
            _runtime:Numeric:Trapping := _errorHandlerLine != 0
        ENDIF
        VAR returns := _returns:ToArray()
        _returns:Clear()
        FOR VAR index := returns:Length-1 DOWNTO 0
            VAR address := relocation:Map(returns[index])
            IF address == NULL
                _returns:Clear()
                EXIT
            ENDIF
            _returns:Push(address)
        NEXT
        FOR VAR index := 0 UPTO _forLoops:Count-1
            VAR frame := _forLoops[index]
            VAR body := relocation:Map(frame:Body)
            IF body == NULL
                _forLoops:Clear()
                EXIT
            ENDIF
            _forLoops[index] := BasicForFrame{frame:VariableName,frame:Limit,frame:Increment,body}
        NEXT
        FOR VAR index := 0 UPTO _whileLoops:Count-1
            VAR frame := _whileLoops[index]
            VAR condition := relocation:Map(frame:Condition)
            VAR closing := relocation:Map(frame:Closing)
            IF condition == NULL .OR. closing == NULL
                _whileLoops:Clear()
                EXIT
            ENDIF
            _whileLoops[index] := BasicWhileFrame{condition,closing}
        NEXT
        _runtime:RefreshProgramFunctions(relocation)
        _program := projected
        _variables:Memory:AcceptProjection(projected)
        _runtime:GuestMemory:AcceptProgram()
        IF current != NULL .AND. mapped == NULL
            THROW BasicRuntimeException{17}
        ENDIF
        RETURN mapped
    END METHOD

    PRIVATE METHOD ExecuteDefSegment(parser AS BasicParser) AS VOID
        VAR selected := BasicDataSegment.DefaultSegment
        IF parser:Match("=")
            selected := BasicArithmetic.WordValue(parser:Expression(1))
        ENDIF
        RequireEnd(parser)
        _runtime:GuestMemory:Segment := selected
    END METHOD

    PRIVATE METHOD ExecutePoke(parser AS BasicParser) AS VOID
        VAR offset := BasicArithmetic.WordValue(parser:Expression(1))
        _runtime:RequireMemoryAccess()
        parser:Require(",")
        VAR value := ReadInteger(parser)
        IF value < 0 .OR. value > 255
            THROW BasicRuntimeException{5}
        ENDIF
        RequireEnd(parser)
        _runtime:GuestMemory:WriteByte(_runtime:GuestMemory:Segment,offset,(BYTE)value)
    END METHOD

    PRIVATE STATIC METHOD ReadByteArgument(parser AS BasicParser) AS BYTE
        VAR value := ReadInteger(parser)
        IF value < 0 .OR. value > 255
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN (BYTE)value
    END METHOD

    PRIVATE METHOD ExecuteOut(parser AS BasicParser) AS VOID
        VAR port := BasicArithmetic.WordValue(parser:Expression(1))
        parser:Require(",")
        VAR value := ReadByteArgument(parser)
        RequireEnd(parser)
        _terminal:Video:Ports:Write(port,value)
    END METHOD

    PRIVATE METHOD ExecuteWait(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR port := BasicArithmetic.WordValue(parser:Expression(1))
        parser:Require(",")
        VAR andMask := (INT)ReadByteArgument(parser)
        VAR xorMask := 0
        IF parser:Match(",")
            xorMask := ReadByteArgument(parser)
        ENDIF
        RequireEnd(parser)
        VAR ports := _terminal:Video:Ports
        _terminal:PublishSnapshot(TRUE)
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            _terminal:WaitUntilReady(cancellation)
            IF ((ports:Read(port) ~ xorMask) & andMask) != 0
                RETURN
            ENDIF
            cancellation.WaitHandle:WaitOne(1)
        ENDDO
    END METHOD

    PRIVATE METHOD ExecuteMemoryImage(parser AS BasicParser, saving AS LOGIC) AS VOID
        _runtime:RequireMemoryAccess()
        TRY
            VAR filename := FilePath(parser:Expression(1):StringValue())
            VAR memory := _runtime:GuestMemory
            IF saving
                parser:Require(",")
                VAR offset := BasicArithmetic.WordValue(parser:Expression(1))
                parser:Require(",")
                VAR count := BasicArithmetic.WordValue(parser:Expression(1))
                RequireEnd(parser)
                BasicMemoryImage.Save(filename,memory:Segment,offset,memory:ReadBlock(memory:Segment,offset,count))
            ELSE
                VAR offset := -1
                IF parser:Match(",")
                    offset := BasicArithmetic.WordValue(parser:Expression(1))
                ENDIF
                RequireEnd(parser)
                VAR memoryImage := BasicMemoryImage.Load(filename)
                VAR selected := IIF(offset < 0,memoryImage:Segment,memory:Segment)
                memory:WriteBlock(selected,IIF(offset < 0,memoryImage:Offset,offset),memoryImage:Payload)
            ENDIF
        CATCH AS UnauthorizedAccessException
            THROW BasicRuntimeException{70}
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD ExecuteClear(parser AS BasicParser) AS VOID
        VAR memory := _variables:Memory
        VAR memoryLimit := memory:TopMemory
        VAR stackBytes := memory:StackSize
        VAR changedLimits := FALSE
        // The first argument is an obsolete nonnegative integer. The second
        // and third arguments use the unsigned-word conversion (BIMISC CLEAR).
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            IF ReadInteger(parser) < 0
                THROW BasicRuntimeException{5}
            ENDIF
        ENDIF
        IF parser:Match(",")
            IF !AtEnd(parser) .AND. parser:Peek() != ","
                memoryLimit := BasicArithmetic.WordValue(parser:Expression(1))
                changedLimits := TRUE
            ENDIF
            IF parser:Match(",") .AND. !AtEnd(parser)
                stackBytes := BasicArithmetic.WordValue(parser:Expression(1))
                changedLimits := TRUE
            ENDIF
        ENDIF
        RequireEnd(parser)
        IF changedLimits
            memory:Configure(memoryLimit,stackBytes)
        ENDIF
        ClearExecution()
    END METHOD
END CLASS
