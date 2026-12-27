USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicSavedParameters
    INTERNAL PROPERTY Address AS INT AUTO GET
    INTERNAL PROPERTY Length AS INT AUTO GET
    INTERNAL PROPERTY Reservation AS INT AUTO GET

    INTERNAL CONSTRUCTOR(address AS INT, length AS INT, reservation AS INT)
        SELF:Address := address
        SELF:Length := length
        SELF:Reservation := reservation
    END CONSTRUCTOR
END CLASS

// GWDATA PARM1 and PARM2 are 100-byte typed variable tables.
// FNDOER builds PARM2 in reverse argument order, saves the previous PARM1
// and its link on the stack, then installs the new function's bindings.
// These fixed work-area addresses belong to the modeled BASIC segment.
INTERNAL SEALED CLASS BasicParameterStorage
    PRIVATE CONST ActiveStart := BasicSessionOptions.ActiveParameters AS INT
    PRIVATE CONST BuildStart := BasicSessionOptions.BuildParameters AS INT
    PRIVATE CONST Capacity := 100 AS INT
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _saved := List<BasicSavedParameters>{} AS List<BasicSavedParameters>
    PRIVATE _activeLength AS INT
    PRIVATE _buildLength AS INT

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment)
        _memory := memory
    END CONSTRUCTOR

    INTERNAL METHOD TryGet(key AS STRING, address OUT INT) AS LOGIC
        VAR position := ActiveStart
        VAR boundary := ActiveStart+_activeLength
        DO WHILE position < boundary
            VAR name := BasicVariableLayout.ReadName(_memory:Bytes,position,boundary,OUT VAR valueAddress)
            position := valueAddress+BasicValueBytes.Size(name[name:Length-1])
            IF position > boundary
                THROW BasicRuntimeException{5}
            ENDIF
            IF name == key
                address := valueAddress
                RETURN TRUE
            ENDIF
        ENDDO
        address := -1
        RETURN FALSE
    END METHOD

    INTERNAL METHOD Append(key AS STRING) AS INT
        VAR header := BasicVariableLayout.NameHeader(key)
        VAR valueSize := BasicValueBytes.Size(key[key:Length-1])
        VAR size := header:Length+valueSize
        // GWEVAL POPASG rejects a block that reaches PRMSIZ.
        IF _buildLength+size >= Capacity
            THROW BasicRuntimeException{5}
        ENDIF
        VAR start := BuildStart+_buildLength
        Array.Copy(header,0,_memory:Bytes,start,header:Length)
        VAR valueAddress := start+header:Length
        Array.Clear(_memory:Bytes,valueAddress,valueSize)
        _buildLength += size
        RETURN valueAddress
    END METHOD

    INTERNAL METHOD Activate(stack AS BasicExecutionStack) AS BasicSavedParameters
        VAR reservation := (_activeLength+5) & ~1
        VAR address := stack:EnterTransient(reservation)
        VAR saved := BasicSavedParameters{address,_activeLength,reservation}
        VAR bytes := _memory:Bytes
        VAR previous := IIF(_saved:Count == 0,0,_saved[_saved:Count-1]:Address)
        BasicValueBytes.WriteWord(bytes,address,previous)
        BasicValueBytes.WriteWord(bytes,address+2,_activeLength)
        Array.Copy(bytes,ActiveStart,bytes,address+4,_activeLength)
        _saved:Add(saved)
        Array.Clear(bytes,ActiveStart,Capacity)
        Array.Copy(bytes,BuildStart,bytes,ActiveStart,_buildLength)
        _activeLength := _buildLength
        DiscardBuild()
        RETURN saved
    END METHOD

    INTERNAL METHOD Restore(saved AS BasicSavedParameters, stack AS BasicExecutionStack) AS VOID
        Array.Clear(_memory:Bytes,ActiveStart,Capacity)
        Array.Copy(_memory:Bytes,saved:Address+4,_memory:Bytes,ActiveStart,saved:Length)
        _activeLength := saved:Length
        _saved:RemoveAt(_saved:Count-1)
        Array.Clear(_memory:Bytes,saved:Address,saved:Reservation)
        stack:LeaveTransient(saved:Reservation)
    END METHOD

    INTERNAL METHOD DiscardBuild() AS VOID
        Array.Clear(_memory:Bytes,BuildStart,_buildLength)
        _buildLength := 0
    END METHOD

    INTERNAL METHOD AddStringDescriptors(descriptors AS List<INT>) AS VOID
        AddBlockDescriptors(descriptors,ActiveStart,_activeLength)
        AddBlockDescriptors(descriptors,BuildStart,_buildLength)
        FOREACH saved AS BasicSavedParameters IN _saved
            AddBlockDescriptors(descriptors,saved:Address+4,saved:Length)
        NEXT
    END METHOD

    PRIVATE METHOD AddBlockDescriptors(descriptors AS List<INT>, start AS INT, length AS INT) AS VOID
        VAR position := start
        VAR boundary := start+length
        DO WHILE position < boundary
            VAR name := BasicVariableLayout.ReadName(_memory:Bytes,position,boundary,OUT VAR valueAddress)
            VAR kind := name[name:Length-1]
            position := valueAddress+BasicValueBytes.Size(kind)
            IF position > boundary
                THROW BasicRuntimeException{5}
            ENDIF
            IF kind == '$'
                descriptors:Add(valueAddress)
            ENDIF
        ENDDO
    END METHOD

    INTERNAL METHOD Clear() AS VOID
        Array.Clear(_memory:Bytes,ActiveStart,Capacity)
        DiscardBuild()
        _saved:Clear()
        _activeLength := 0
    END METHOD
END CLASS
