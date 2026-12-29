USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicVariables
    // Reserve ten transient descriptors in the interpreter work area.
    PRIVATE CONST TemporaryStart := BasicSessionOptions.TemporaryStrings AS INT
    PRIVATE CONST TemporaryScratch := TemporaryStart+30 AS INT
    PRIVATE INITONLY _temporaries := BasicValue[]{10} AS BasicValue[]
    PRIVATE _temporaryCount AS INT
    PRIVATE _scratchActive AS LOGIC
    INTERNAL PROPERTY Memory AS BasicDataSegment AUTO GET
    INTERNAL PROPERTY Parameters AS BasicParameterStorage AUTO GET
    INTERNAL PROPERTY NumericContext AS BasicNumericContext? AUTO GET SET
    PRIVATE _scalars := Dictionary<STRING,INT>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,INT>
    PRIVATE _functionSlots := Dictionary<STRING,INT>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,INT>
    PRIVATE _arrays := Dictionary<STRING,BasicArrayStorage>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,BasicArrayStorage>
    PRIVATE INITONLY _defaults := <CHAR>{'!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!'} AS CHAR[]
    PRIVATE _arrayBase AS INT
    PRIVATE _baseLocked AS LOGIC
    PRIVATE _storageDirty AS LOGIC

    PUBLIC CONSTRUCTOR()
        SELF(BasicSessionOptions{})
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(options AS BasicSessionOptions)
        Memory := BasicDataSegment{options}
        Parameters := BasicParameterStorage{Memory}
    END CONSTRUCTOR

    INTERNAL METHOD Key(name AS STRING) AS STRING
        IF name:Length == 0
            THROW BasicRuntimeException{2}
        ENDIF
        VAR first := Char.ToUpperInvariant(name[0])
        IF first < 'A' .OR. first > 'Z'
            THROW BasicRuntimeException{2}
        ENDIF
        VAR suffix := IIF("$%!#":Contains(name[name:Length-1]),name[name:Length-1],_defaults[(INT)first-(INT)'A'])
        VAR bare := IIF("$%!#":Contains(name[name:Length-1]),name:Substring(0,name:Length-1),name):ToUpperInvariant()
        FOREACH character AS CHAR IN bare
            IF !Char.IsAsciiLetter(character) .AND. !Char.IsAsciiDigit(character) .AND. character != '.'
                THROW BasicRuntimeException{2}
            ENDIF
        NEXT
        RETURN bare:Substring(0,Math.Min(40,bare:Length))+suffix:ToString()
    END METHOD

    PUBLIC METHOD DefineType(first AS CHAR, last AS CHAR, kind AS CHAR) AS VOID
        IF first < 'A' .OR. last > 'Z' .OR. first > last
            THROW BasicRuntimeException{2}
        ENDIF
        FOR VAR index := (INT)first-(INT)'A' UPTO (INT)last-(INT)'A'
            _defaults[index] := kind
        NEXT
    END METHOD

    PUBLIC METHOD OptionBase(lower AS INT) AS VOID
        IF lower != 0 .AND. lower != 1
            THROW BasicRuntimeException{2}
        ENDIF
        IF _baseLocked .AND. lower != _arrayBase
            THROW BasicRuntimeException{10}
        ENDIF
        _arrayBase := lower
        _baseLocked := TRUE
    END METHOD

    PUBLIC METHOD GetValue(name AS STRING) AS BasicValue
        RETURN GetValue(BasicVariableReference{name,Array.Empty<INT>()})
    END METHOD

    PUBLIC METHOD GetValue(reference AS BasicVariableReference) AS BasicValue
        RefreshStorage()
        VAR k := Key(reference:Name)
        VAR kind := k[k:Length-1]
        IF reference:Indices:Length > 0
            RETURN ResolveArray(k,reference:Indices:Length):GetValue(reference:Indices)
        ENDIF
        IF Parameters:TryGet(k,OUT VAR address) .OR. _scalars:TryGetValue(k,OUT address)
            RETURN Memory:ReadValue(address,kind)
        ENDIF
        // BIPTRG SMKVAR/FINZER: evaluating an undefined scalar returns zero
        // or the empty string without creating a variable-table entry.
        RETURN IIF(kind == '$',BasicValue{""},BasicValue{0,kind})
    END METHOD

    PUBLIC METHOD SetValue(name AS STRING, value AS BasicValue) AS VOID
        SetValue(BasicVariableReference{name,Array.Empty<INT>()},value)
    END METHOD

    PUBLIC METHOD SetValue(reference AS BasicVariableReference, value AS BasicValue) AS VOID
        VAR k := Key(reference:Name)
        VAR kind := k[k:Length-1]
        VAR address := AddressOf(reference,TRUE)
        StoreValue(address,kind,value)
    END METHOD

    INTERNAL METHOD StoreValue(address AS INT, kind AS CHAR, value AS BasicValue) AS VOID
        IF kind == '$'
            value:StringValue()
            VAR slot := Array.IndexOf(_temporaries,value)
            IF slot >= 0
                VAR descriptor := TemporaryStart+slot*3
                // LET transfers a temporary string instead of duplicating it.
                Array.Copy(Memory:Bytes,descriptor,Memory:Bytes,address,3)
                _temporaries[slot] := NULL
                Array.Clear(Memory:Bytes,descriptor,3)
                TrimTemporaryTop()
            ELSE
                Memory:WriteValue(address,kind,value,StringDescriptors())
            ENDIF
        ELSE
            Memory:WriteValue(address,kind,value,NULL,NumericContext)
        ENDIF
    END METHOD

    INTERNAL METHOD PrepareStringTarget(reference AS BasicVariableReference, copyLiteral AS LOGIC) AS VOID
        VAR target := StringTarget(reference)
        IF copyLiteral
            DetachStringLiteral(target)
        ENDIF
    END METHOD

    PRIVATE METHOD StringTarget(reference AS BasicVariableReference) AS BasicValue
        VAR address := AddressOf(reference,TRUE)
        VAR keyText := Key(reference:Name)
        IF !keyText:EndsWith('$')
            THROW BasicRuntimeException{13}
        ENDIF
        RETURN Memory:ReadValue(address,'$')
    END METHOD

    PRIVATE METHOD DetachStringLiteral(target AS BasicValue) AS VOID
        IF target:ProgramStringAddress >= 0 .AND. target:Text:Length != 0
            Memory:ReplaceString(target:StringDescriptorAddress,Memory:Options:CodePage:Encode(target:Text),StringDescriptors())
        ENDIF
    END METHOD

    INTERNAL METHOD JustifyString(reference AS BasicVariableReference, source AS BasicValue, rightJustified AS LOGIC) AS VOID
        source:StringValue()
        VAR target := StringTarget(reference)
        VAR length := target:Text:Length
        IF length == 0
            RETURN
        ENDIF
        IF target:ProgramStringAddress >= 0
            // DSKCOM LSETA/MADESC reuses a released RHS temporary when
            // the new string fits without collection. Otherwise retain
            // its descriptor as a root while allocating the replacement.
            VAR slot := Array.IndexOf(_temporaries,source)
            IF slot >= 0 .AND. slot == _temporaryCount-1
                VAR available := Memory:FreeBytes+Memory:ReclaimableTemporaryBytes(TemporaryStart+slot*3)
                IF length <= available
                    ReleaseTemporary(source)
                ENDIF
            ENDIF
            DetachStringLiteral(target)
        ENDIF
        Memory:JustifyString(target:StringDescriptorAddress,source,rightJustified)
    END METHOD

    INTERNAL METHOD ReplaceSubstring(reference AS BasicVariableReference, first AS INT, requested AS INT, source AS BasicValue) AS VOID
        source:StringValue()
        IF requested == 0
            RETURN
        ENDIF
        VAR target := StringTarget(reference)
        IF first > target:Text:Length
            THROW BasicRuntimeException{5}
        ENDIF
        DetachStringLiteral(target)
        Memory:ReplaceSubstring(target:StringDescriptorAddress,first-1,requested,source)
    END METHOD

    INTERNAL METHOD BindField(reference AS BasicVariableReference, pointer AS INT, length AS INT) AS VOID
        IF !Key(reference:Name):EndsWith('$')
            THROW BasicRuntimeException{13}
        ENDIF
        VAR descriptor := AddressOf(reference,TRUE)
        Memory:Bytes[descriptor] := (BYTE)length
        BasicValueBytes.WriteWord(Memory:Bytes,descriptor+1,pointer)
    END METHOD

    INTERNAL METHOD EnsureReference(reference AS BasicVariableReference) AS VOID
        AddressOf(reference,TRUE)
    END METHOD

    INTERNAL METHOD Pointer(reference AS BasicVariableReference) AS INT
        RETURN AddressOf(reference,FALSE)
    END METHOD

    PRIVATE METHOD AddressOf(reference AS BasicVariableReference, allocateScalar AS LOGIC) AS INT
        RefreshStorage()
        VAR k := Key(reference:Name)
        IF reference:Indices:Length > 0
            VAR storage := ResolveArray(k,reference:Indices:Length)
            RETURN storage:DataAddress+storage:Offset(reference:Indices)
        ENDIF
        IF Parameters:TryGet(k,OUT VAR address) .OR. _scalars:TryGetValue(k,OUT address)
            RETURN address
        ENDIF
        IF !allocateScalar
            THROW BasicRuntimeException{5}
        ENDIF
        address := AllocateScalarSlot(k,FALSE)
        _scalars:Add(k,address)
        RETURN address
    END METHOD

    INTERNAL METHOD FunctionSlot(name AS STRING) AS INT
        RefreshStorage()
        VAR k := Key(name)
        IF !_functionSlots:TryGetValue(k,OUT VAR address)
            address := AllocateScalarSlot(k,TRUE)
            _functionSlots:Add(k,address)
        ENDIF
        RETURN address
    END METHOD

    PRIVATE METHOD AllocateScalarSlot(k AS STRING, functionName AS LOGIC) AS INT
        VAR header := BasicVariableLayout.NameHeader(k,functionName)
        VAR size := BasicValueBytes.Size(k[k:Length-1])
        VAR address := Memory:AllocateScalar(header,size,StringDescriptors())
        FOREACH storage AS BasicArrayStorage IN _arrays:Values
            storage:Relocate(header:Length+size)
        NEXT
        RETURN address
    END METHOD

    PRIVATE METHOD ResolveArray(k AS STRING, rank AS INT) AS BasicArrayStorage
        IF !_arrays:TryGetValue(k,OUT VAR storage)
            VAR limits := INT[]{rank}
            Array.Fill(limits,10)
            Dimension(BasicVariableReference{k,limits})
            storage := _arrays[k]
        ENDIF
        RETURN storage
    END METHOD

    INTERNAL METHOD ExistingArray(name AS STRING) AS BasicArrayStorage
        RefreshStorage()
        IF !_arrays:TryGetValue(Key(name),OUT VAR storage)
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN storage
    END METHOD

    PUBLIC METHOD Dimension(reference AS BasicVariableReference) AS VOID
        RefreshStorage()
        IF reference:Indices:Length == 0
            RETURN
        ENDIF
        VAR k := Key(reference:Name)
        IF _arrays:ContainsKey(k)
            THROW BasicRuntimeException{10}
        ENDIF
        VAR kind := k[k:Length-1]
        VAR payloadSize := BasicArrayStorage.CalculateSize(reference:Indices,_arrayBase,kind)
        VAR header := BasicVariableLayout.ArrayHeader(k,reference:Indices,_arrayBase,payloadSize)
        VAR start := Memory:AllocateArray(header,payloadSize,StringDescriptors())
        _arrays.Add(k,BasicArrayStorage{Memory,start,start+header:Length,reference:Indices,_arrayBase,kind})
        _baseLocked := TRUE
    END METHOD

    PUBLIC METHOD Erase(name AS STRING) AS VOID
        VAR storage := ExistingArray(name)
        VAR start := storage:RecordAddress
        VAR count := storage:RecordLength
        Memory:EraseArray(start,count)
        _arrays:Remove(Key(name))
        FOREACH following AS BasicArrayStorage IN _arrays:Values
            IF following:RecordAddress > start
                following:Relocate(-count)
            ENDIF
        NEXT
    END METHOD

    PUBLIC METHOD Swap(left AS BasicVariableReference, right AS BasicVariableReference) AS VOID
        Swap(left,{ => right })
    END METHOD

    INTERNAL METHOD Swap(left AS BasicVariableReference, readRight AS Func<BasicVariableReference>) AS VOID
        // BIMISC SWAP saves the first operand and ARYTAB before even
        // scanning the comma or evaluating the second operand's indices.
        VAR firstAddress := AddressOf(left,TRUE)
        VAR firstKey := Key(left:Name)
        VAR kind := firstKey[firstKey:Length-1]
        VAR size := BasicValueBytes.Size(kind)
        VAR saved := BYTE[]{size}
        Array.Copy(Memory:Bytes,firstAddress,saved,0,size)
        VAR previousScalarEnd := Memory:ScalarEnd
        VAR right := readRight()
        VAR secondAddress := AddressOf(right,TRUE)
        VAR secondKey := Key(right:Name)
        IF kind != secondKey[secondKey:Length-1]
            THROW BasicRuntimeException{13}
        ENDIF
        // Reject scalar allocation anywhere during the second reference.
        IF previousScalarEnd != Memory:ScalarEnd
            THROW BasicRuntimeException{5}
        ENDIF
        firstAddress := AddressOf(left,FALSE)
        IF kind == '$'
            // The first descriptor remains a live string root while the
            // second reference is evaluated. Use its updated heap pointer
            // if that evaluation collected strings.
            Array.Copy(Memory:Bytes,firstAddress,saved,0,size)
        ENDIF
        Array.Copy(Memory:Bytes,secondAddress,Memory:Bytes,firstAddress,size)
        Array.Copy(saved,0,Memory:Bytes,secondAddress,size)
    END METHOD

    INTERNAL METHOD FreeMemory(collect AS LOGIC) AS INT
        IF collect
            Memory:CollectStrings(StringDescriptors())
        ENDIF
        RETURN Memory:FreeBytes
    END METHOD

    INTERNAL METHOD MaterializeTemporary(value AS BasicValue) AS BasicValue
        IF value:Kind != '$' .OR. value:ProgramStringAddress >= 0 .OR. value:Text:Length == 0 .OR. Array.IndexOf(_temporaries,value) >= 0
            RETURN value
        ENDIF
        IF _temporaryCount == _temporaries:Length
            THROW BasicRuntimeException{16}
        ENDIF
        VAR slot := _temporaryCount
        Memory:WriteValue(TemporaryStart+slot*3,'$',value,StringDescriptors())
        _temporaries[slot] := value
        _temporaryCount++
        RETURN value
    END METHOD

    INTERNAL METHOD MachineStringDescriptor(value AS BasicValue, scratch AS INT) AS INT
        // USRFN passes the descriptor itself. Keep variable and temporary
        // descriptors live, and give program literals a stack descriptor.
        IF value:StringDescriptorAddress >= 0
            RETURN value:StringDescriptorAddress
        ENDIF
        VAR slot := Array.IndexOf(_temporaries,value)
        IF slot < 0 .AND. value:ProgramStringAddress < 0 .AND. value:Text:Length != 0
            MaterializeTemporary(value)
            slot := Array.IndexOf(_temporaries,value)
        ENDIF
        IF slot >= 0
            RETURN TemporaryStart+slot*3
        ENDIF
        Memory:Bytes[scratch] := (BYTE)value:Text:Length
        BasicValueBytes.WriteWord(Memory:Bytes,scratch+1,Math.Max(0,value:ProgramStringAddress))
        RETURN scratch
    END METHOD

    INTERNAL METHOD FinishResult(value AS BasicValue, arguments AS IReadOnlyList<BasicValue>) AS BasicValue
        IF value:Kind != '$' .OR. value:ProgramStringAddress >= 0 .OR. value:Text:Length == 0 .OR. Array.IndexOf(_temporaries,value) >= 0
            ReleaseArguments(arguments,value)
            RETURN value
        ENDIF
        // CAT/STRINI build the result in DSCTMP before freeing the old
        // operands, then PUTTMP installs its descriptor on the temp stack.
        _scratchActive := TRUE
        TRY
            Memory:WriteValue(TemporaryScratch,'$',value,StringDescriptors())
            ReleaseArguments(arguments,value)
            IF _temporaryCount == _temporaries:Length
                THROW BasicRuntimeException{16}
            ENDIF
            Array.Copy(Memory:Bytes,TemporaryScratch,Memory:Bytes,TemporaryStart+_temporaryCount*3,3)
            Array.Clear(Memory:Bytes,TemporaryScratch,3)
            _temporaries[_temporaryCount] := value
            _temporaryCount++
            RETURN value
        FINALLY
            Memory:ReleaseTemporary(TemporaryScratch)
            _scratchActive := FALSE
        END TRY
    END METHOD

    PRIVATE METHOD ReleaseArguments(arguments AS IReadOnlyList<BasicValue>, result AS BasicValue) AS VOID
        FOR VAR index := arguments:Count-1 DOWNTO 0
            IF !Object.ReferenceEquals(arguments[index],result)
                ReleaseTemporary(arguments[index])
            ENDIF
        NEXT
    END METHOD

    INTERNAL METHOD ReleaseTemporary(value AS BasicValue) AS VOID
        VAR slot := Array.IndexOf(_temporaries,value)
        // FRETMS frees only the last allocated descriptor.
        IF slot >= 0 .AND. slot == _temporaryCount-1
            Memory:ReleaseTemporary(TemporaryStart+slot*3)
            _temporaries[slot] := NULL
            TrimTemporaryTop()
        ENDIF
    END METHOD

    PRIVATE METHOD TrimTemporaryTop() AS VOID
        DO WHILE _temporaryCount > 0 .AND. _temporaries[_temporaryCount-1] == NULL
            _temporaryCount--
        ENDDO
    END METHOD

    INTERNAL METHOD ReleaseTemporaries() AS VOID
        TrimTemporaryTop()
        DO WHILE _temporaryCount > 0
            ReleaseTemporary(_temporaries[_temporaryCount-1])
        ENDDO
    END METHOD

    PRIVATE METHOD StringDescriptors() AS List<INT>
        RefreshStorage()
        VAR descriptors := List<INT>{}
        IF _scratchActive
            descriptors:Add(TemporaryScratch)
        ENDIF
        FOR VAR slot := 0 UPTO _temporaries:Length-1
            IF _temporaries[slot] != NULL
                descriptors:Add(TemporaryStart+slot*3)
            ENDIF
        NEXT
        FOREACH entry AS KeyValuePair<STRING,INT> IN _scalars
            IF entry.Key:EndsWith('$')
                descriptors:Add(entry.Value)
            ENDIF
        NEXT
        Parameters:AddStringDescriptors(descriptors)
        FOREACH storage AS BasicArrayStorage IN _arrays:Values
            IF storage:Kind == '$'
                FOR VAR offset := 0 UPTO storage:ByteLength-1 STEP 3
                    descriptors:Add(storage:DataAddress+offset)
                NEXT
            ENDIF
        NEXT
        RETURN descriptors
    END METHOD

    // Guest writes can change the name or dimension bytes, so address lookup
    // treats the table indexes as derived metadata. A damaged table remains
    // inspectable and repairable through guest memory, or can be cleared.
    INTERNAL METHOD MemoryWritten(offset AS INT) AS VOID
        IF offset >= Memory:ProgramEnd .AND. offset < Memory:ArrayEnd
            _storageDirty := TRUE
        ENDIF
    END METHOD

    PRIVATE METHOD RefreshStorage() AS VOID
        IF !_storageDirty
            RETURN
        ENDIF
        VAR scalars := Dictionary<STRING,INT>{StringComparer.OrdinalIgnoreCase}
        VAR functions := Dictionary<STRING,INT>{StringComparer.OrdinalIgnoreCase}
        VAR arrays := Dictionary<STRING,BasicArrayStorage>{StringComparer.OrdinalIgnoreCase}
        VAR bytes := Memory:Bytes
        VAR address := Memory:ProgramEnd
        DO WHILE address < Memory:ScalarEnd
            VAR k := BasicVariableLayout.ReadName(bytes,address,Memory:ScalarEnd,OUT VAR valueAddress,OUT VAR functionName)
            address := valueAddress+BasicValueBytes.Size(k[k:Length-1])
            VAR table := IIF(functionName,functions,scalars)
            IF address > Memory:ScalarEnd .OR. !table:TryAdd(k,valueAddress)
                THROW BasicRuntimeException{5}
            ENDIF
        ENDDO
        DO WHILE address < Memory:ArrayEnd
            VAR k := BasicVariableLayout.ReadName(bytes,address,Memory:ArrayEnd,OUT VAR sizeAddress)
            IF sizeAddress > Memory:ArrayEnd-3
                THROW BasicRuntimeException{5}
            ENDIF
            VAR following := sizeAddress+2+BasicValueBytes.ReadWord(bytes,sizeAddress)
            VAR rank := (INT)bytes[sizeAddress+2]
            VAR dataAddress := sizeAddress+3+2*rank
            IF rank == 0 .OR. following > Memory:ArrayEnd .OR. dataAddress > following
                THROW BasicRuntimeException{5}
            ENDIF
            VAR limits := INT[]{rank}
            FOR VAR index := 0 UPTO rank-1
                limits[rank-1-index] := BasicValueBytes.ReadWord(bytes,sizeAddress+3+2*index)+_arrayBase-1
            NEXT
            VAR storage := BasicArrayStorage{Memory,address,dataAddress,limits,_arrayBase,k[k:Length-1]}
            IF dataAddress+storage:ByteLength != following .OR. !arrays:TryAdd(k,storage)
                THROW BasicRuntimeException{5}
            ENDIF
            address := following
        ENDDO
        _scalars := scalars
        _functionSlots := functions
        _arrays := arrays
        _storageDirty := FALSE
    END METHOD

    PUBLIC METHOD Clear() AS VOID
        _scalars:Clear()
        _functionSlots:Clear()
        _arrays:Clear()
        _storageDirty := FALSE
        Memory:ClearData()
        Parameters:Clear()
        Array.Clear(_temporaries)
        _temporaryCount := 0
        _scratchActive := FALSE
        Array.Clear(Memory:Bytes,TemporaryStart,_temporaries:Length*3+3)
        Array.Fill(_defaults,'!')
        _arrayBase := 0
        _baseLocked := FALSE
    END METHOD
END CLASS
