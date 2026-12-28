USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// BASIC's program, scalar table, array table and descending string heap
// share one 16-bit data segment. CLEAR bounds allocation, while the actual
// segment includes the bytes reserved beyond BASIC's memory limit.
INTERNAL SEALED CLASS BasicDataSegment
    PUBLIC CONST DefaultSegment := 0x13AD AS INT
    PUBLIC CONST ReservedStack := 220 AS INT // OEM.H NUMLEV = 110 words.
    INTERNAL PROPERTY Options AS BasicSessionOptions AUTO GET
    PUBLIC PROPERTY ProgramOrigin AS INT => Options:ProgramOrigin
    PUBLIC PROPERTY Bytes AS BYTE[] AUTO GET := BYTE[]{65536}
    PUBLIC PROPERTY TopMemory AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY StackSize AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY StringCeiling AS INT => TopMemory-StackSize-2
    PUBLIC PROPERTY ProgramEnd AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY ScalarEnd AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY ArrayEnd AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY StringBottom AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY FreeBytes AS INT => StringBottom-ArrayEnd
    PRIVATE _bodyAddresses := Dictionary<INT,INT>{} AS Dictionary<INT,INT>

    PUBLIC CONSTRUCTOR(options AS BasicSessionOptions)
        SELF:Options := options
        TopMemory := options:MaximumMemory & 65534
        StackSize := options:InitialStackSize
        ProgramEnd := ProgramOrigin+3
        ClearData()
        FOR VAR number := 0 UPTO options:MaxFiles
            BasicFileControlBlock{SELF,number}:InitializeNumber(number)
        NEXT
    END CONSTRUCTOR

    PUBLIC METHOD BodyAddress(lineNumber AS INT) AS INT
        RETURN IIF(_bodyAddresses:TryGetValue(lineNumber,OUT VAR address),address,-1)
    END METHOD

    PUBLIC METHOD InstallProgram(program AS BasicProgram, keepVariables AS LOGIC) AS VOID
        InstallPrepared(PrepareProgram(program,keepVariables),keepVariables)
    END METHOD

    INTERNAL METHOD PrepareProgram(program AS BasicProgram, keepVariables AS LOGIC) AS BasicProgramImage
        VAR programImage := BasicProgramImage{program,ProgramOrigin}
        VAR following := ProgramOrigin+programImage:Bytes:Length
        IF following > StringCeiling .OR. (keepVariables .AND. following != ProgramEnd)
            THROW BasicRuntimeException{7}
        ENDIF
        RETURN programImage
    END METHOD

    INTERNAL METHOD InstallPrepared(programImage AS BasicProgramImage, keepVariables AS LOGIC) AS VOID
        Array.Copy(programImage:Bytes,0,Bytes,ProgramOrigin,programImage:Bytes:Length)
        ProgramEnd := ProgramOrigin+programImage:Bytes:Length
        _bodyAddresses := programImage:BodyAddresses
        IF !keepVariables
            ClearData()
        ENDIF
    END METHOD

    // CHAIN prepares a complete replacement in a separate segment. Transfer
    // its live program, variables and strings while retaining the fixed file
    // workspace and any guest bytes outside the language allocation.
    INTERNAL METHOD AdoptLanguage(source AS BasicDataSegment) AS VOID
        Array.Copy(source:Bytes,ProgramOrigin,Bytes,ProgramOrigin,source:ArrayEnd-ProgramOrigin)
        VAR stringBytes := source:StringCeiling-source:StringBottom
        Array.Copy(source:Bytes,source:StringBottom+1,Bytes,source:StringBottom+1,stringBytes)
        ProgramEnd := source:ProgramEnd
        ScalarEnd := source:ScalarEnd
        ArrayEnd := source:ArrayEnd
        StringBottom := source:StringBottom
        _bodyAddresses := source:_bodyAddresses
    END METHOD

    PUBLIC METHOD ProjectProgram(previous AS BasicProgram) AS BasicProgram
        // POKE/BLOAD can alter the stored records. Check the actual links
        // against token boundaries and the allocated program extent before
        // accepting a new execution projection.
        VAR projected := BasicProgram{Options:CodePage}
        projected:IsProtected := previous:IsProtected
        projected:LastLineNumber := previous:LastLineNumber
        VAR address := ProgramOrigin+1
        VAR previousNumber := -1
        IF Bytes[ProgramOrigin] != 0
            THROW BasicRuntimeException{2}
        ENDIF
        TRY
            DO WHILE address <= ProgramEnd-2
                VAR following := BasicValueBytes.ReadWord(Bytes,address)
                IF following == 0
                    IF address+2 != ProgramEnd
                        THROW BasicRuntimeException{2}
                    ENDIF
                    RETURN projected
                ENDIF
                IF following <= address+4 .OR. following > ProgramEnd-2
                    THROW BasicRuntimeException{2}
                ENDIF
                VAR number := BasicValueBytes.ReadWord(Bytes,address+2)
                IF number <= previousNumber .OR. number > 65529
                    THROW BasicRuntimeException{2}
                ENDIF
                VAR body := BasicProgramTokens.Read(Bytes,address+4,OUT VAR nextRecord,Options:CodePage)
                IF nextRecord != following
                    THROW BasicRuntimeException{2}
                ENDIF
                projected:StoreLine(BasicProgramLine{number,body})
                previousNumber := number
                address := following
            ENDDO
        CATCH AS BasicRuntimeException
            THROW BasicRuntimeException{2}
        END TRY
        THROW BasicRuntimeException{2}
    END METHOD

    PUBLIC METHOD AcceptProjection(projected AS BasicProgram) AS VOID
        _bodyAddresses := BasicProgramImage{projected,ProgramOrigin}:BodyAddresses
    END METHOD

    PUBLIC METHOD Configure(memoryLimit AS INT, stackBytes AS INT) AS VOID
        // BIMISC CLEAR validates both limits before resetting variables.
        IF memoryLimit == 65535
            THROW BasicRuntimeException{7}
        ENDIF
        IF memoryLimit <= 0 .OR. memoryLimit > Options:MaximumMemory .OR. stackBytes <= 0
            THROW BasicRuntimeException{5}
        ENDIF
        IF stackBytes <= ReservedStack+20 .OR. memoryLimit-stackBytes <= ProgramEnd+20
            THROW BasicRuntimeException{7}
        ENDIF
        TopMemory := memoryLimit
        StackSize := stackBytes
    END METHOD

    PUBLIC METHOD ClearData() AS VOID
        ScalarEnd := ProgramEnd
        ArrayEnd := ProgramEnd
        StringBottom := StringCeiling
    END METHOD

    PUBLIC METHOD RequireStack(usedBytes AS INT) AS VOID
        IF usedBytes > StackSize-ReservedStack
            THROW BasicRuntimeException{7}
        ENDIF
    END METHOD

    PUBLIC METHOD AllocateScalar(header AS BYTE[], valueSize AS INT, stringDescriptors AS List<INT>) AS INT
        VAR count := header:Length+valueSize
        RequireRoom(count,stringDescriptors,7)
        VAR start := ScalarEnd
        // BIPTRG SMKVAR moves the entire array table up for a new scalar.
        Array.Copy(Bytes,start,Bytes,start+count,ArrayEnd-start)
        Array.Copy(header,0,Bytes,start,header:Length)
        Array.Clear(Bytes,start+header:Length,valueSize)
        ScalarEnd += count
        ArrayEnd += count
        RETURN start+header:Length
    END METHOD

    PUBLIC METHOD AllocateArray(header AS BYTE[], payloadSize AS INT, stringDescriptors AS List<INT>) AS INT
        VAR count := header:Length+payloadSize
        RequireRoom(count,stringDescriptors,7)
        VAR start := ArrayEnd
        Array.Copy(header,0,Bytes,start,header:Length)
        Array.Clear(Bytes,start+header:Length,payloadSize)
        ArrayEnd += count
        RETURN start
    END METHOD

    PUBLIC METHOD EraseArray(start AS INT, count AS INT) AS VOID
        Array.Copy(Bytes,start+count,Bytes,start,ArrayEnd-start-count)
        ArrayEnd -= count
    END METHOD

    PUBLIC METHOD ReadValue(address AS INT, kind AS CHAR) AS BasicValue
        IF address < 0 .OR. address > Bytes:Length-BasicValueBytes.Size(kind)
            THROW BasicRuntimeException{5}
        ENDIF
        IF kind != '$'
            RETURN BasicValueBytes.ReadNumeric(Bytes,address,kind)
        ENDIF
        VAR pointer := StringPointer(address,OUT VAR length)
        VAR contents := BYTE[]{length}
        Array.Copy(Bytes,pointer,contents,0,length)
        VAR programAddress := IIF(pointer > ProgramOrigin .AND. pointer+length <= ProgramEnd,pointer,-1)
        RETURN BasicValue{Options:CodePage:Decode(contents),programAddress,address}
    END METHOD

    PUBLIC METHOD WriteValue(address AS INT, kind AS CHAR, value AS BasicValue, stringDescriptors AS List<INT>, context := NULL AS BasicNumericContext?) AS VOID
        IF kind != '$'
            BasicValueBytes.WriteNumeric(Bytes,address,kind,value,context)
            RETURN
        ENDIF
        VAR contents := Options:CodePage:Encode(value:StringValue())
        VAR pointer := value:ProgramStringAddress
        IF pointer <= ProgramOrigin .OR. pointer+contents:Length > ProgramEnd
            pointer := 0
            IF contents:Length > 0
                RequireRoom(contents:Length,stringDescriptors,14)
                StringBottom -= contents:Length
                pointer := StringBottom+1
                Array.Copy(contents,0,Bytes,pointer,contents:Length)
            ENDIF
        ENDIF
        Bytes[address] := (BYTE)contents:Length
        BasicValueBytes.WriteWord(Bytes,address+1,pointer)
    END METHOD

    PUBLIC METHOD ReleaseTemporary(descriptor AS INT) AS VOID
        StringBottom += ReclaimableTemporaryBytes(descriptor)
        Array.Clear(Bytes,descriptor,3)
    END METHOD

    INTERNAL METHOD ReclaimableTemporaryBytes(descriptor AS INT) AS INT
        VAR pointer := BasicValueBytes.ReadWord(Bytes,descriptor+1)
        VAR length := (INT)Bytes[descriptor]
        // BISTRS FRETMS reclaims the most recent allocation immediately.
        IF length > 0 .AND. pointer == StringBottom+1 .AND. pointer+length <= StringCeiling+1
            RETURN length
        ENDIF
        RETURN 0
    END METHOD

    PUBLIC METHOD ReplaceString(address AS INT, contents AS BYTE[], descriptors AS List<INT>) AS VOID
        VAR pointer := StringPointer(address,OUT VAR length)
        IF length != contents:Length
            THROW BasicRuntimeException{5}
        ENDIF
        IF length == 0
            RETURN
        ENDIF
        IF pointer > ProgramOrigin .AND. pointer+length <= ProgramEnd
            WriteValue(address,'$',BasicValue{Options:CodePage:Decode(contents)},descriptors)
        ELSEIF pointer <= ProgramOrigin .OR. pointer > ArrayEnd
            Array.Copy(contents,0,Bytes,pointer,length)
        ELSE
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    INTERNAL METHOD JustifyString(address AS INT, source AS BasicValue, rightJustified AS LOGIC) AS VOID
        VAR pointer := WritableStringPointer(address,OUT VAR length)
        VAR count := Math.Min(length,source:Text:Length)
        VAR padding := length-count
        VAR leading := IIF(rightJustified,padding,0)
        CopyStringBytes(pointer+leading,source,count,leading,padding-leading)
    END METHOD

    INTERNAL METHOD ReplaceSubstring(address AS INT, offset AS INT, requested AS INT, source AS BasicValue) AS VOID
        VAR pointer := WritableStringPointer(address,OUT VAR length)
        IF offset < 0 .OR. offset >= length .OR. requested < 0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR count := Math.Min(requested,Math.Min(length-offset,source:Text:Length))
        CopyStringBytes(pointer+offset,source,count,0,0)
    END METHOD

    PRIVATE METHOD StringPointer(address AS INT, length OUT INT) AS INT
        IF address < 0 .OR. address > Bytes:Length-3
            THROW BasicRuntimeException{5}
        ENDIF
        length := (INT)Bytes[address]
        VAR pointer := BasicValueBytes.ReadWord(Bytes,address+1)
        IF pointer+length > Bytes:Length
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN pointer
    END METHOD

    PRIVATE METHOD WritableStringPointer(address AS INT, length OUT INT) AS INT
        VAR pointer := StringPointer(address,OUT length)
        IF length != 0 .AND. pointer > ProgramOrigin .AND. pointer <= ArrayEnd
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN pointer
    END METHOD

    PRIVATE METHOD CopyStringBytes(destination AS INT, source AS BasicValue, count AS INT, leading AS INT, trailing AS INT) AS VOID
        LOCAL sourceBytes AS BYTE[]
        LOCAL sourceOffset := 0 AS INT
        IF source:StringDescriptorAddress >= 0 .AND. source:ProgramStringAddress < 0
            // A variable or FIELD source may alias the destination. Read
            // its live pointer after any allocation or string collection.
            sourceOffset := StringPointer(source:StringDescriptorAddress,OUT VAR sourceLength)
            IF count > sourceLength
                THROW BasicRuntimeException{5}
            ENDIF
            sourceBytes := Bytes
        ELSE
            // Program literals and computed results have independent values.
            sourceBytes := Options:CodePage:Encode(source:StringValue())
        ENDIF
        // DSKCOM BLKFIL/COPLOP and BISTRS MID$LP copy forward, including
        // across overlapping fields. RSET pads first and LSET pads last.
        Array.Fill(Bytes,(BYTE)32,destination-leading,leading)
        FOR VAR index := 0 UPTO count-1
            Bytes[destination+index] := sourceBytes[sourceOffset+index]
        NEXT
        Array.Fill(Bytes,(BYTE)32,destination+count,trailing)
    END METHOD

    PUBLIC METHOD CollectStrings(descriptors AS List<INT>) AS VOID
        // BISTRS GARBA2 moves live strings from the highest address down,
        // rewriting descriptors. Program literals never occupy heap space.
        VAR live := List<INT>{}
        FOREACH descriptor AS INT IN descriptors
            VAR pointer := BasicValueBytes.ReadWord(Bytes,descriptor+1)
            VAR length := (INT)Bytes[descriptor]
            IF pointer+length > Bytes:Length
                THROW BasicRuntimeException{5}
            ENDIF
            IF length > 0 .AND. pointer > StringBottom .AND. pointer+length <= StringCeiling+1
                live:Add(descriptor)
            ENDIF
        NEXT
        live:Sort({ left,right => CompareStringDescriptors(left,right) })
        // Validate the complete collection before changing any descriptors.
        // The source snapshot also makes overlapping guest-edited descriptors
        // independent of the order in which the destinations are written.
        VAR used := 0
        VAR previousPointer := -1
        FOREACH descriptor AS INT IN live
            VAR pointer := BasicValueBytes.ReadWord(Bytes,descriptor+1)
            IF pointer != previousPointer
                used += Bytes[descriptor]
                previousPointer := pointer
            ENDIF
        NEXT
        IF used > StringCeiling-ArrayEnd
            THROW BasicRuntimeException{14}
        ENDIF
        VAR original := (BYTE[])Bytes:Clone()
        VAR nextBottom := StringCeiling
        VAR originalPointer := -1
        VAR replacementPointer := 0
        FOREACH descriptor AS INT IN live
            VAR pointer := BasicValueBytes.ReadWord(Bytes,descriptor+1)
            VAR length := (INT)Bytes[descriptor]
            IF pointer != originalPointer
                nextBottom -= length
                replacementPointer := nextBottom+1
                Array.Copy(original,pointer,Bytes,replacementPointer,length)
                originalPointer := pointer
            ENDIF
            BasicValueBytes.WriteWord(Bytes,descriptor+1,replacementPointer)
        NEXT
        StringBottom := nextBottom
    END METHOD

    PRIVATE METHOD CompareStringDescriptors(left AS INT, right AS INT) AS INT
        VAR comparison := BasicValueBytes.ReadWord(Bytes,right+1)-BasicValueBytes.ReadWord(Bytes,left+1)
        RETURN IIF(comparison == 0,(INT)Bytes[right]-(INT)Bytes[left],comparison)
    END METHOD

    PRIVATE METHOD RequireRoom(count AS INT, descriptors AS List<INT>, errorCode AS INT) AS VOID
        IF count > FreeBytes
            CollectStrings(descriptors)
            IF count > FreeBytes
                THROW BasicRuntimeException{errorCode}
            ENDIF
        ENDIF
    END METHOD
END CLASS
