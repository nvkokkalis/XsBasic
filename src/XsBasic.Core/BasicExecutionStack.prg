USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

INTERNAL ABSTRACT CLASS BasicControlFrame
    INTERNAL PROPERTY Size AS INT AUTO GET

    PROTECTED CONSTRUCTOR(size AS INT)
        SELF:Size := size
    END CONSTRUCTOR

    INTERNAL ABSTRACT METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS BasicControlFrame?
END CLASS

INTERNAL SEALED CLASS BasicReturnFrame INHERIT BasicControlFrame
    INTERNAL PROPERTY Address AS BasicAddress AUTO GET
    INTERNAL PROPERTY EventIndex AS INT AUTO GET

    INTERNAL CONSTRUCTOR(address AS BasicAddress, eventIndex := -1 AS INT)
        SUPER(8)
        SELF:Address := address
        SELF:EventIndex := eventIndex
    END CONSTRUCTOR

    INTERNAL OVERRIDE METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS BasicControlFrame?
        VAR mapped := map(Address)
        RETURN IIF(mapped == NULL,NULL,BasicReturnFrame{mapped,EventIndex})
    END METHOD
END CLASS

INTERNAL SEALED CLASS BasicForFrame INHERIT BasicControlFrame
    INTERNAL PROPERTY VariableName AS STRING AUTO GET
    INTERNAL PROPERTY Limit AS BasicValue AUTO GET
    INTERNAL PROPERTY Increment AS BasicValue AUTO GET
    INTERNAL PROPERTY Body AS BasicAddress AUTO GET
    INTERNAL PROPERTY Closing AS BasicAddress AUTO GET

    INTERNAL CONSTRUCTOR(variableName AS STRING, limit AS BasicValue, increment AS BasicValue, body AS BasicAddress, closing AS BasicAddress)
        SUPER(20)
        SELF:VariableName := variableName
        SELF:Limit := limit
        SELF:Increment := increment
        SELF:Body := body
        SELF:Closing := closing
    END CONSTRUCTOR

    INTERNAL OVERRIDE METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS BasicControlFrame?
        VAR bodyAddress := map(Body)
        VAR closingAddress := map(Closing)
        RETURN IIF(bodyAddress == NULL .OR. closingAddress == NULL,NULL,BasicForFrame{VariableName,Limit,Increment,bodyAddress,closingAddress})
    END METHOD
END CLASS

INTERNAL SEALED CLASS BasicWhileFrame INHERIT BasicControlFrame
    INTERNAL PROPERTY Condition AS BasicAddress AUTO GET
    INTERNAL PROPERTY Closing AS BasicAddress AUTO GET

    INTERNAL CONSTRUCTOR(condition AS BasicAddress, closing AS BasicAddress)
        SUPER(8)
        SELF:Condition := condition
        SELF:Closing := closing
    END CONSTRUCTOR

    INTERNAL OVERRIDE METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS BasicControlFrame?
        VAR conditionAddress := map(Condition)
        VAR closingAddress := map(Closing)
        RETURN IIF(conditionAddress == NULL .OR. closingAddress == NULL,NULL,BasicWhileFrame{conditionAddress,closingAddress})
    END METHOD
END CLASS

// GWMAIN FNDFOR, NEXT86 NEXT and FIVEO FNDWND traverse the same
// stack. Loop searches cross the other loop kind and stop at GOSUB.
// Frame sizes include the 8086 alignment byte and GOSUB event word.
INTERNAL SEALED CLASS BasicExecutionStack
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _frames := List<BasicControlFrame>{} AS List<BasicControlFrame>
    PRIVATE _persistentBytes AS INT
    PRIVATE _transientBytes AS INT
    INTERNAL PROPERTY Depth AS INT => _frames:Count
    INTERNAL PROPERTY AvailableBytes AS INT => _memory:StackSize-BasicDataSegment.ReservedStack-_persistentBytes-_transientBytes
    INTERNAL PROPERTY EventFrameRemoved AS Action<INT>? AUTO GET SET

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment)
        _memory := memory
    END CONSTRUCTOR

    INTERNAL METHOD Require(additionalBytes AS INT) AS VOID
        _memory:RequireStack(_persistentBytes+_transientBytes+additionalBytes)
    END METHOD

    INTERNAL METHOD EnterTransient(count AS INT) AS INT
        Require(count)
        _transientBytes += count
        RETURN _memory:TopMemory-_persistentBytes-_transientBytes+1
    END METHOD

    INTERNAL METHOD LeaveTransient(count AS INT) AS VOID
        _transientBytes -= count
    END METHOD

    INTERNAL METHOD Push(frame AS BasicControlFrame) AS VOID
        Require(frame:Size)
        _frames:Add(frame)
        _persistentBytes += frame:Size
    END METHOD

    INTERNAL METHOD Truncate(depth AS INT) AS VOID
        FOR VAR index := _frames:Count-1 DOWNTO depth
            VAR frame := _frames[index] ASTYPE BasicReturnFrame
            IF frame != NULL .AND. frame:EventIndex >= 0
                EventFrameRemoved?:Invoke(frame:EventIndex)
            ENDIF
            _persistentBytes -= _frames[index]:Size
            _frames:RemoveAt(index)
        NEXT
    END METHOD

    INTERNAL METHOD Clear() AS VOID
        Truncate(0)
        _transientBytes := 0
    END METHOD

    INTERNAL METHOD PopReturn() AS BasicAddress
        FOR VAR index := _frames:Count-1 DOWNTO 0
            VAR frame := _frames[index] ASTYPE BasicReturnFrame
            IF frame != NULL
                Truncate(index)
                RETURN frame:Address
            ENDIF
        NEXT
        Truncate(0)
        THROW BasicRuntimeException{3}
    END METHOD

    INTERNAL METHOD RemovePreviousFor(name AS STRING, body AS BasicAddress) AS VOID
        FOR VAR index := _frames:Count-1 DOWNTO 0
            IF _frames[index] IS BasicReturnFrame
                EXIT
            ENDIF
            VAR frame := _frames[index] ASTYPE BasicForFrame
            IF frame != NULL .AND. frame:VariableName == name .AND. frame:Body:SamePosition(body)
                Truncate(index)
                RETURN
            ENDIF
        NEXT
    END METHOD

    INTERNAL METHOD MatchFor(name AS STRING?, closing AS BasicAddress) AS BasicForFrame
        FOR VAR index := _frames:Count-1 DOWNTO 0
            IF _frames[index] IS BasicReturnFrame
                EXIT
            ENDIF
            VAR frame := _frames[index] ASTYPE BasicForFrame
            IF frame == NULL .OR. (name != NULL .AND. name != frame:VariableName)
                LOOP
            ENDIF
            Truncate(index+1)
            IF !frame:Closing:SamePosition(closing)
                EXIT
            ENDIF
            RETURN frame
        NEXT
        THROW BasicRuntimeException{1}
    END METHOD

    INTERNAL METHOD TakeWhile(closing AS BasicAddress) AS BasicWhileFrame?
        FOR VAR index := _frames:Count-1 DOWNTO 0
            IF _frames[index] IS BasicReturnFrame
                EXIT
            ENDIF
            VAR frame := _frames[index] ASTYPE BasicWhileFrame
            IF frame != NULL .AND. frame:Closing:SamePosition(closing)
                Truncate(index)
                RETURN frame
            ENDIF
        NEXT
        RETURN NULL
    END METHOD

    INTERNAL METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS VOID
        FOR VAR index := 0 UPTO _frames:Count-1
            VAR mapped := _frames[index]:Relocate(map)
            IF mapped == NULL
                Truncate(index)
                RETURN
            ENDIF
            _frames[index] := mapped
        NEXT
    END METHOD
END CLASS
