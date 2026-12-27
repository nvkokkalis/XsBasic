USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicVariables
    // FIVEO CHAIN preserves selected typed records, detaches program string
    // literals and moves the variable tables around the replacement program.
    // Build that complete layout before applying it to the live segment.
    INTERNAL METHOD PrepareChain(before AS BasicProgram, after AS BasicProgram, scalars AS HashSet<STRING>, arrays AS HashSet<STRING>, transferAll AS LOGIC, merge AS LOGIC, chainAddress AS INT) AS BasicVariables
        RefreshStorage()
        VAR staged := BasicVariables{Memory:Options}
        staged:Memory:Configure(Memory:TopMemory,Memory:StackSize)
        staged:Memory:InstallProgram(after,FALSE)
        staged:_arrayBase := _arrayBase
        staged:_baseLocked := _baseLocked
        IF merge
            Array.Copy(_defaults,staged:_defaults,_defaults:Length)
        ENDIF

        VAR position := Memory:ProgramEnd
        DO WHILE position < Memory:ScalarEnd
            VAR keyText := BasicVariableLayout.ReadName(Memory:Bytes,position,Memory:ScalarEnd,OUT VAR sourceAddress,OUT VAR functionName)
            VAR kind := keyText[keyText:Length-1]
            position := sourceAddress+BasicValueBytes.Size(kind)
            IF functionName
                IF merge .AND. transferAll
                    VAR pointer := RelocatedFunction(before,after,staged:Memory,BasicValueBytes.ReadWord(Memory:Bytes,sourceAddress),chainAddress)
                    IF pointer != 0
                        BasicValueBytes.WriteWord(staged:Memory:Bytes,staged:FunctionSlot(keyText),pointer)
                    ENDIF
                ENDIF
            ELSEIF transferAll .OR. scalars:Contains(keyText)
                VAR destination := staged:AllocateScalarSlot(keyText,FALSE)
                staged:_scalars:Add(keyText,destination)
                CopyChainValue(staged,sourceAddress,destination,kind)
            ENDIF
        ENDDO

        // The physical array order affects VARPTR and the subsequent scalar
        // relocation rules, so retain it even after ERASE or guest edits.
        VAR ordered := List<KeyValuePair<STRING,BasicArrayStorage>>{_arrays}
        ordered:Sort({ left,right => left:Value:RecordAddress:CompareTo(right:Value:RecordAddress) })
        FOREACH entry AS KeyValuePair<STRING,BasicArrayStorage> IN ordered
            IF !transferAll .AND. !arrays:Contains(entry:Key)
                LOOP
            ENDIF
            VAR storage := entry:Value
            staged:Dimension(BasicVariableReference{entry:Key,storage:Limits})
            VAR destination := staged:_arrays[entry:Key]
            IF storage:Kind == '$'
                FOR VAR offset := 0 UPTO storage:ByteLength-1 STEP 3
                    CopyChainValue(staged,storage:DataAddress+offset,destination:DataAddress+offset,'$')
                NEXT
            ELSE
                Array.Copy(Memory:Bytes,storage:DataAddress,staged:Memory:Bytes,destination:DataAddress,storage:ByteLength)
            ENDIF
        NEXT
        RETURN staged
    END METHOD

    PRIVATE METHOD CopyChainValue(staged AS BasicVariables, sourceAddress AS INT, destination AS INT, kind AS CHAR) AS VOID
        IF kind != '$'
            Array.Copy(Memory:Bytes,sourceAddress,staged:Memory:Bytes,destination,BasicValueBytes.Size(kind))
            RETURN
        ENDIF
        VAR length := (INT)Memory:Bytes[sourceAddress]
        VAR pointer := BasicValueBytes.ReadWord(Memory:Bytes,sourceAddress+1)
        // Static file buffers neither move with the program nor occupy the
        // descending string heap. Their descriptors remain aliases.
        VAR options := Memory:Options
        VAR relative := pointer-BasicSessionOptions.WorkspaceSize-BasicSessionOptions.FileHeaderSize
        IF relative >= 0
            VAR slot := relative/(BasicSessionOptions.FileHeaderSize+options:MaxRecordLength)
            IF slot >= 1 .AND. slot <= options:MaxFiles
                VAR start := options:FileBlock(slot)+BasicSessionOptions.FileHeaderSize
                IF pointer >= start .AND. pointer+length <= start+options:MaxRecordLength
                    Array.Copy(Memory:Bytes,sourceAddress,staged:Memory:Bytes,destination,3)
                    RETURN
                ENDIF
            ENDIF
        ENDIF
        VAR contents := Memory:ReadValue(sourceAddress,'$'):Text
        staged:Memory:WriteValue(destination,'$',BasicValue{contents},staged:StringDescriptors())
    END METHOD

    PRIVATE METHOD RelocatedFunction(before AS BasicProgram, after AS BasicProgram, destination AS BasicDataSegment, pointer AS INT, chainAddress AS INT) AS INT
        IF pointer == 0 .OR. pointer >= chainAddress
            RETURN 0
        ENDIF
        FOREACH line AS BasicProgramLine IN before:ExecutionLines
            VAR offset := pointer-Memory:BodyAddress(line:Number)
            IF offset < 0 .OR. offset >= line:Encoded:Length
                LOOP
            ENDIF
            VAR replacement := after:FindLine(line:Number)
            IF replacement != NULL .AND. line:Encoded:SequenceEqual(replacement:Encoded)
                RETURN destination:BodyAddress(line:Number)+offset
            ENDIF
            RETURN 0
        NEXT
        RETURN 0
    END METHOD

    INTERNAL METHOD AdoptChain(staged AS BasicVariables) AS VOID
        Memory:AdoptLanguage(staged:Memory)
        _arrayBase := staged:_arrayBase
        _baseLocked := staged:_baseLocked
        Array.Copy(staged:_defaults,_defaults,26)
        _storageDirty := TRUE
        RefreshStorage()
    END METHOD
END CLASS
