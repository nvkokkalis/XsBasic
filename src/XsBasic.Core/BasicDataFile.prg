USING System
USING System.IO
NAMESPACE XsBasic.Core

// MSDOSU FDB fields and I/O buffers live in the guest data segment. Host
// handles remain ordinary managed resources associated with each slot.
INTERNAL SEALED PARTIAL CLASS BasicDataFile IMPLEMENTS IDisposable
    PRIVATE CONST SectorSize := 128 AS INT
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _disk AS BasicDiskHandle?
    PRIVATE _position AS INT64
    PRIVATE _closed AS LOGIC
    INTERNAL PROPERTY Number AS INT AUTO GET
    INTERNAL PROPERTY Spec AS BasicFileSpec AUTO GET
    INTERNAL PROPERTY Mode AS BasicFileMode AUTO GET
    INTERNAL PROPERTY GrantedAccess AS FileAccess AUTO GET
    INTERNAL PROPERTY RecordLength AS INT AUTO GET
    INTERNAL PROPERTY Block AS INT AUTO GET
    INTERNAL PROPERTY SectorAddress AS INT => Block+57
    INTERNAL PROPERTY RecordAddress AS INT => Block+BasicSessionOptions.FileHeaderSize
    INTERNAL PROPERTY Bytes AS BYTE[] => _memory:Bytes

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment, number AS INT, spec AS BasicFileSpec, mode AS BasicFileMode, requestedAccess AS FileAccess, recordLength AS INT, disk AS BasicDiskHandle?)
        _memory := memory
        SELF:Number := number
        SELF:Spec := spec
        SELF:Mode := mode
        SELF:GrantedAccess := requestedAccess
        SELF:RecordLength := recordLength
        _disk := disk
        Block := memory:Options:FileBlock(number)
        Array.Clear(Bytes,Block,BasicSessionOptions.FileHeaderSize+memory:Options:MaxRecordLength)
        Bytes[Block+1] := (BYTE)number
        Bytes[Block+6] := (BYTE)IIF(mode == BasicFileMode.Append,BasicFileMode.Output,mode)
        Bytes[Block+53] := 255
        BasicValueBytes.WriteWord(Bytes,Block+185,recordLength)
        IF spec:Device == BasicFileDevice.Disk
            Bytes[Block+52] := (BYTE)IIF(spec:Drive == ' ',0,(INT)spec:Drive-(INT)'A'+1)
            Bytes[Block+7] := Bytes[Block+52]
            VAR name := BasicDosFileSystem.DosName(Path.GetFileName(spec:HostPath)) ?? ""
            VAR padded := Path.GetFileNameWithoutExtension(name):PadRight(8)+Path.GetExtension(name):TrimStart('.'):PadRight(3)
            Array.Copy(BasicText.Encode(padded),0,Bytes,Block+8,11)
            IF _disk != NULL
                UpdateSize()
                IF mode == BasicFileMode.Append
                    PositionForAppend()
                ENDIF
            ENDIF
        ENDIF
    END CONSTRUCTOR

    PRIVATE METHOD UpdateSize() AS VOID
        VAR length := _disk:Length
        BasicValueBytes.WriteWord(Bytes,Block+23,(INT)(length & 65535))
        BasicValueBytes.WriteWord(Bytes,Block+25,(INT)((length >> 16) & 65535))
    END METHOD

    PRIVATE METHOD PositionForAppend() AS VOID
        VAR length := _disk:Length
        _position := length
        IF length == 0
            RETURN
        ENDIF
        VAR lastSector := ((length-1)/SectorSize)*SectorSize
        VAR count := _disk:ReadAt(lastSector,Bytes,SectorAddress,(INT)(length-lastSector))
        FOR VAR index := 0 UPTO count-1
            IF Bytes[SectorAddress+index] == 26
                _position := lastSector+index
                EXIT
            ENDIF
        NEXT
    END METHOD

    INTERNAL METHOD ReadProgramBytes() AS BYTE[]
        IF _disk == NULL
            IF Spec:Device == BasicFileDevice.NullDevice
                RETURN Array.Empty<BYTE>()
            ENDIF
            THROW BasicRuntimeException{54}
        ENDIF
        IF _disk:Length > Int32.MaxValue
            THROW BasicRuntimeException{7}
        ENDIF
        VAR result := BYTE[]{(INT)_disk:Length}
        VAR count := _disk:ReadAt(0,result,0,result:Length)
        IF count != result:Length
            Array.Resize<BYTE>(REF result,count)
        ENDIF
        RETURN result
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        IF _closed
            RETURN
        ENDIF
        _closed := TRUE
        TRY
            IF _disk != NULL .AND. (Mode == BasicFileMode.Output .OR. Mode == BasicFileMode.Append)
                _disk:WriteAt(_position,<BYTE>{26},0,1)
                _disk:SetLength(_position+1)
                UpdateSize()
            ENDIF
        FINALLY
            Bytes[Block+6] := 0
            _disk?:Dispose()
        END TRY
    END METHOD
END CLASS
