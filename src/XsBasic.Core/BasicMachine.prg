USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// The CPU and BASIC memory commands use the same physical bus.
INTERNAL SEALED CLASS BasicMachineBus IMPLEMENTS IBasic8086Bus
    PRIVATE INITONLY _memory AS BasicGuestMemory
    PRIVATE INITONLY _ports AS BasicPortBus
    PRIVATE INITONLY _cancellation AS CancellationToken

    INTERNAL CONSTRUCTOR(memory AS BasicGuestMemory, ports AS BasicPortBus, cancellation AS CancellationToken)
        _memory := memory
        _ports := ports
        _cancellation := cancellation
    END CONSTRUCTOR

    PUBLIC METHOD ReadMemory(address AS INT) AS BYTE
        RETURN _memory:ReadPhysicalByte(address,_cancellation)
    END METHOD

    PUBLIC METHOD WriteMemory(address AS INT, value AS BYTE) AS VOID
        _memory:WritePhysicalByte(address,value,_cancellation)
    END METHOD

    PUBLIC METHOD ReadMemoryWord(firstAddress AS INT, secondAddress AS INT) AS INT
        RETURN _memory:ReadPhysicalWord(firstAddress,secondAddress,_cancellation)
    END METHOD

    PUBLIC METHOD WriteMemoryWord(firstAddress AS INT, secondAddress AS INT, value AS INT) AS VOID
        _memory:WritePhysicalWord(firstAddress,secondAddress,value,_cancellation)
    END METHOD

    PUBLIC METHOD ReadPort(port AS INT) AS BYTE
        RETURN (BYTE)_ports:Read(port,_cancellation)
    END METHOD

    PUBLIC METHOD WritePort(port AS INT, value AS BYTE) AS VOID
        _ports:Write(port,value,_cancellation)
    END METHOD
END CLASS

// The synthetic firmware segment is distinct from the existing ROM font
// at F000:FA6E. Each IVT entry is ordinary guest RAM and may be replaced.
INTERNAL SEALED PARTIAL CLASS BasicMachine IMPLEMENTS IDisposable
    INTERNAL CONST FirmwareSegment := 0xF000 AS INT
    PRIVATE CONST ReturnOffset := 0x0100 AS INT
    PRIVATE CONST InterruptOffset := 0x0200 AS INT
    PRIVATE CONST InterruptStride := 4 AS INT
    PRIVATE INITONLY _runtime AS BasicRuntime
    PRIVATE INITONLY _usr := INT[]{10} AS INT[]
    INTERNAL PROPERTY LastDiagnostic AS STRING? AUTO GET PRIVATE SET

    INTERNAL CONSTRUCTOR(runtime AS BasicRuntime)
        _runtime := runtime
        // GWDATA initializes USRTAB once. BIMISC CLEARC does not reset it.
        Array.Fill<INT>(_usr,0xFFFF)
        FOR VAR vector := 0 UPTO 255
            VAR entry := InterruptOffset+vector*InterruptStride
            VAR address := vector*4
            _runtime:GuestMemory:WriteByte(0,address,(BYTE)(entry & 255),CancellationToken.None)
            _runtime:GuestMemory:WriteByte(0,address+1,(BYTE)(entry >> 8),CancellationToken.None)
            _runtime:GuestMemory:WriteByte(0,address+2,(BYTE)(FirmwareSegment & 255),CancellationToken.None)
            _runtime:GuestMemory:WriteByte(0,address+3,(BYTE)(FirmwareSegment >> 8),CancellationToken.None)
        NEXT
        InitializeDosHandles()
    END CONSTRUCTOR

    INTERNAL METHOD DefineUsr(index AS INT, address AS INT) AS VOID
        _usr[index] := address
    END METHOD

    INTERNAL METHOD Call(entry AS INT, addresses AS IReadOnlyList<INT>, farArguments AS LOGIC, cancellation AS CancellationToken) AS VOID
        Invoke(entry,addresses,farArguments,NULL,cancellation)
    END METHOD

    INTERNAL METHOD InvokeUsr(index AS INT, argument AS BasicValue, cancellation AS CancellationToken) AS BasicValue
        TRY
            // GWEVAL USRFN tests the FFFF sentinel and branches to FCERR.
            IF _usr[index] == 0xFFFF
                THROW BasicRuntimeException{5}
            ENDIF
            VAR result := Invoke(_usr[index],Array.Empty<INT>(),FALSE,argument,cancellation)
            IF result == NULL
                THROW InvalidOperationException{"Missing USR result."}
            ENDIF
            RETURN result
        CATCH
            _runtime:Variables:ReleaseTemporary(argument)
            THROW
        END TRY
    END METHOD

    PRIVATE METHOD Invoke(entry AS INT, addresses AS IReadOnlyList<INT>, farArguments AS LOGIC, argument AS BasicValue?, cancellation AS CancellationToken) AS BasicValue?
        LastDiagnostic := NULL
        VAR stack := _runtime:ExecutionStack
        VAR scratchBytes := IIF(argument == NULL,0,12)
        VAR parameterBytes := addresses:Count*IIF(farArguments,4,2)
        // Four return-address bytes and room for the even stack alignment.
        stack:Require(parameterBytes+scratchBytes+6)
        VAR reservation := stack:AvailableBytes
        VAR lower := stack:EnterTransient(reservation)
        VAR upper := lower+reservation
        TRY
            VAR processor := Basic8086{BasicMachineBus{_runtime:GuestMemory,_runtime:Ports,cancellation}}
            processor:DS := BasicDataSegment.DefaultSegment
            processor:ES := processor:DS
            processor:SS := processor:DS
            processor:CS := _runtime:GuestMemory:Segment
            processor:IP := entry
            processor:Flags := Basic8086.InterruptFlag
            VAR stackTop := (upper-1) & 0xFFFE
            processor:SP := stackTop-scratchBytes
            VAR returnSp := processor:SP
            processor:StackAccess := { segmentValue,offsetValue =>
                IF segmentValue == BasicDataSegment.DefaultSegment .AND. (offsetValue < lower .OR. offsetValue+1 >= returnSp)
                    RaiseFault(processor,7,"Machine-code stack exhausted")
                ENDIF
            }
            FOREACH address AS INT IN addresses
                IF farArguments
                    processor:Push(BasicDataSegment.DefaultSegment)
                ENDIF
                processor:Push(address)
            NEXT
            VAR fac := stackTop-8
            IF argument != NULL
                PrepareArgument(processor,argument,fac,returnSp)
            ENDIF
            processor:Push(FirmwareSegment)
            processor:Push(ReturnOffset)
            Execute(processor,returnSp,cancellation)
            IF argument != NULL
                RETURN ReadResult(argument,fac)
            ENDIF
            RETURN NULL
        FINALLY
            stack:LeaveTransient(reservation)
            _runtime:Terminal:PublishSnapshot(FALSE)
        END TRY
    END METHOD

    PRIVATE METHOD PrepareArgument(processor AS Basic8086, argument AS BasicValue, fac AS INT, descriptor AS INT) AS VOID
        VAR bytes := _runtime:Variables:Memory:Bytes
        Array.Clear(bytes,fac,8)
        processor:AL := BasicValueBytes.Size(argument:Kind)
        processor:BX := fac+4
        IF argument:Kind == '$'
            processor:DX := _runtime:Variables:MachineStringDescriptor(argument,descriptor)
            BasicValueBytes.WriteWord(bytes,fac+4,processor:DX)
        ELSE
            VAR address := IIF(argument:Kind == '#',fac,fac+4)
            BasicValueBytes.WriteNumeric(bytes,address,argument:Kind,argument,_runtime:Numeric)
        ENDIF
    END METHOD

    PRIVATE METHOD ReadResult(argument AS BasicValue, fac AS INT) AS BasicValue
        VAR variables := _runtime:Variables
        VAR memory := variables:Memory
        IF argument:Kind == '$'
            VAR descriptor := BasicValueBytes.ReadWord(memory:Bytes,fac+4)
            VAR value := memory:ReadValue(descriptor,'$')
            // The returned descriptor may be on the borrowed CPU stack.
            // Retain a normal BASIC temporary or a real program literal.
            VAR result := BasicValue{value:Text,value:ProgramStringAddress}
            RETURN variables:FinishResult(result,<BasicValue>{argument})
        ENDIF
        RETURN BasicValueBytes.ReadNumeric(memory:Bytes,IIF(argument:Kind == '#',fac,fac+4),argument:Kind)
    END METHOD

    PRIVATE METHOD Execute(processor AS Basic8086, returnSp AS INT, cancellation AS CancellationToken) AS VOID
        VAR limit := _runtime:Variables:Memory:Options:MachineInstructionLimit
        LOCAL work := 0 AS INT64
        LOCAL checkpoint AS Action
        checkpoint := { =>
            cancellation.ThrowIfCancellationRequested()
            IF limit != 0 .AND. work >= limit
                RaiseFault(processor,73,"Machine instruction limit exceeded")
            ENDIF
            work++
            IF (work & 255) == 0
                _runtime:Terminal:WaitUntilReady(cancellation)
                _runtime:Terminal:PublishSnapshot(FALSE)
            ENDIF
        }
        TRY
            DO WHILE processor:CS != FirmwareSegment .OR. processor:IP != ReturnOffset
                IF processor:Halted
                    RaiseFault(processor,73,"HLT requires a hardware interrupt")
                ENDIF
                IF processor:CS == FirmwareSegment .AND. processor:IP >= InterruptOffset .AND. ;
                    processor:IP < InterruptOffset+256*InterruptStride .AND. (processor:IP-InterruptOffset)%InterruptStride == 0
                    checkpoint:Invoke()
                    DispatchInterrupt(processor,(processor:IP-InterruptOffset)/InterruptStride,cancellation)
                    processor:InterruptReturn()
                ELSE
                    processor:Step(checkpoint)
                ENDIF
            ENDDO
        CATCH ex AS Basic8086Exception
            LastDiagnostic := ex:Message
            THROW BasicRuntimeException{73,ex:Message}
        END TRY
        // CALL86 and USRFN enter with DS=ES=SS and expect a FAR return
        // that restores the caller's stack and segment registers.
        IF (processor:LastOpcode != 0xCA .AND. processor:LastOpcode != 0xCB .AND. processor:LastOpcode != 0xC8 .AND. processor:LastOpcode != 0xC9) .OR. ;
            processor:SS != BasicDataSegment.DefaultSegment .OR. processor:DS != processor:SS .OR. processor:ES != processor:SS .OR. processor:SP != returnSp
            RaiseFault(processor,5,"Machine-code routine did not restore the BASIC call frame")
        ENDIF
    END METHOD

    PRIVATE METHOD RaiseFault(processor AS Basic8086, code AS INT, reason AS STRING) AS VOID
        VAR diagnostic := processor:CS:ToString("X4")+":"+processor:IP:ToString("X4")+" "+reason
        LastDiagnostic := diagnostic
        THROW BasicRuntimeException{code,diagnostic}
    END METHOD
END CLASS
