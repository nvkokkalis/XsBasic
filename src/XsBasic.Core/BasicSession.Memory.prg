USING System
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD RefreshProgram(current AS BasicAddress?) AS BasicAddress?
        IF !_runtime:GuestMemory:ProgramDirty
            RETURN current
        ENDIF
        VAR projected := _variables:Memory:ProjectProgram(_program)
        VAR relocation := BasicProgramRelocation{_program,projected,_variables:Memory:ProgramOrigin}
        VAR mapped := relocation:Map(current)
        _continuation := relocation:Map(_continuation)
        _runtime:Errors:Relocate({ address => relocation:Map(address) })
        _runtime:Events:Relocate({ address => relocation:Map(address) })
        _runtime:ExecutionStack:Relocate({ address => relocation:Map(address) })
        _variables:Memory:AcceptProjection(projected)
        AcceptProgram(projected)
        IF current != NULL .AND. mapped == NULL
            THROW BasicRuntimeException{17}
        ENDIF
        RETURN mapped
    END METHOD

    PRIVATE METHOD ExecuteDefSegment(parser AS BasicParser) AS VOID
        VAR selected := BasicDataSegment.DefaultSegment
        IF parser:Match("=")
            selected := BasicArithmetic.WordValue(parser:Expression(1))
        ELSE
            RequireEnd(parser)
        ENDIF
        // GWEVAL DEFNC2 installs the segment after a complete argument.
        _runtime:GuestMemory:Segment := selected
    END METHOD

    PRIVATE METHOD ExecutePoke(parser AS BasicParser) AS VOID
        VAR offset := BasicArithmetic.WordValue(parser:Expression(1))
        _runtime:RequireMemoryAccess()
        parser:Require(",")
        VAR value := ReadByteArgument(parser)
        // GWMAIN POKE/POKEX stores the byte before the final syntax check.
        _runtime:GuestMemory:WriteByte(_runtime:GuestMemory:Segment,offset,value,parser:Cancellation)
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
        // GWEVAL FNOUT returns after the port write.
        _runtime:Ports:Write(port,value,parser:Cancellation)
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
        VAR ports := _runtime:Ports
        _terminal:PublishSnapshot(TRUE)
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            _terminal:WaitUntilReady(cancellation)
            IF ((ports:Read(port,cancellation) ~ xorMask) & andMask) != 0
                RETURN
            ENDIF
            cancellation.WaitHandle:WaitOne(1)
        ENDDO
    END METHOD

    PRIVATE METHOD ExecuteMemoryImage(parser AS BasicParser, saving AS LOGIC) AS VOID
        _runtime:RequireMemoryAccess()
        TRY
            VAR spec := ProgramSpec(parser:Expression(1):StringValue(),IIF(saving,BasicFileMode.Output,BasicFileMode.@@Input))
            VAR memory := _runtime:GuestMemory
            IF saving
                parser:Require(",")
                VAR offset := BasicArithmetic.WordValue(parser:Expression(1))
                parser:Require(",")
                VAR count := BasicArithmetic.WordValue(parser:Expression(1))
                RequireEnd(parser)
                VAR content := BasicMemoryImage.Encode(memory:Segment,offset,memory:ReadBlock(memory:Segment,offset,count,parser:Cancellation))
                _runtime:Files:WriteProgram(spec,content,TRUE,parser:Cancellation)
            ELSE
                VAR offset := -1
                IF parser:Match(",")
                    offset := BasicArithmetic.WordValue(parser:Expression(1))
                ENDIF
                RequireEnd(parser)
                VAR memoryImage := _runtime:Files:ReadMemoryImage(spec,parser:Cancellation)
                VAR selected := IIF(offset < 0,memoryImage:Segment,memory:Segment)
                memory:WriteBlock(selected,IIF(offset < 0,memoryImage:Offset,offset),memoryImage:Payload,parser:Cancellation)
            ENDIF
        CATCH ex AS UnauthorizedAccessException
            THROW FileError(ex)
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD ExecuteClear(parser AS BasicParser) AS VOID
        // BIMISC CLEAR closes the files before processing memory arguments.
        _runtime:Files:CloseAll()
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
        ClearExecution(TRUE)
    END METHOD
END CLASS
