USING System
USING System.IO
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// MSDOSU FDB fields and I/O buffers live in the guest data segment. Host
// handles remain ordinary managed resources associated with each slot.
INTERNAL SEALED PARTIAL CLASS BasicDataFile IMPLEMENTS IDisposable, IBasicOutputDevice
    PRIVATE CONST SectorSize := 128 AS INT
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _disk AS BasicDiskHandle?
    PRIVATE INITONLY _characterDevice AS IBasicCharacterDevice?
    PRIVATE INITONLY _serial AS BasicSerialConnection?
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _printers AS BasicPrinters
    PRIVATE INITONLY _errors AS BasicDosErrors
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

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment, number AS INT, spec AS BasicFileSpec, mode AS BasicFileMode, requestedAccess AS FileAccess, recordLength AS INT, disk AS BasicDiskHandle?, terminal AS BasicTextTerminal, printers AS BasicPrinters, errors AS BasicDosErrors, characterDevice := NULL AS IBasicCharacterDevice?, serialConnection := NULL AS BasicSerialConnection?)
        _memory := memory
        SELF:Number := number
        SELF:Spec := spec
        SELF:Mode := mode
        SELF:GrantedAccess := requestedAccess
        SELF:RecordLength := recordLength
        _disk := disk
        _characterDevice := characterDevice
        _serial := serialConnection
        _terminal := terminal
        _printers := printers
        _errors := errors
        Block := memory:Options:FileBlock(number)
        Array.Clear(Bytes,Block,BasicSessionOptions.FileHeaderSize+memory:Options:MaxRecordLength)
        Bytes[Block+1] := (BYTE)number
        Bytes[Block+6] := (BYTE)IIF(mode == BasicFileMode.Append,BasicFileMode.Output,mode)
        Bytes[Block+53] := 255
        BasicValueBytes.WriteWord(Bytes,Block+185,recordLength)
        IF spec:Device == BasicFileDevice.Screen
            Bytes[Block+53] := (BYTE)terminal:Width
        ELSEIF IsPrinter
            Bytes[Block+53] := (BYTE)Printer:Width
        ELSEIF _serial != NULL
            Bytes[Block+53] := (BYTE)_serial:Width
        ENDIF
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
                ELSEIF mode == BasicFileMode.@@Input
                    FillInputSector()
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
        _sectorStart := lastSector
        FOR VAR index := 0 UPTO count-1
            IF Bytes[SectorAddress+index] == 26
                _position := lastSector+index
                EXIT
            ENDIF
        NEXT
        _sectorCount := (INT)(_position-lastSector)
        IF _sectorCount == SectorSize
            _sectorStart := _position
            _sectorCount := 0
        ENDIF
        Bytes[Block+47] := (BYTE)_sectorCount
    END METHOD

    INTERNAL METHOD ReadProgramBytes(cancellation AS CancellationToken) AS BYTE[]
        _errors:Begin(Spec)
        IF _disk == NULL
            VAR content := List<BYTE>{}
            DO WHILE TRUE
                VAR character := ReadByte(cancellation,FALSE)
                IF character < 0
                    RETURN content:ToArray()
                ENDIF
                content:Add((BYTE)character)
            ENDDO
        ENDIF
        IF _disk:Length > Int32.MaxValue
            THROW BasicRuntimeException{7}
        ENDIF
        VAR result := BYTE[]{(INT)_disk:Length}
        VAR count := _disk:ReadAt(0,result,0,result:Length)
        IF count != result:Length
            Array.Resize<BYTE>(REF result,count)
        ENDIF
        _errors:Clear()
        RETURN result
    END METHOD

    INTERNAL METHOD WriteProgramBytes(content AS BYTE[], cancellation AS CancellationToken) AS VOID
        VAR count := content:Length
        IF count > 0 .AND. content[count-1] == 26
            count--
        ENDIF
        FOR VAR index := 0 UPTO count-1
            cancellation.ThrowIfCancellationRequested()
            WriteByte(content[index],cancellation)
        NEXT
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        IF _closed
            RETURN
        ENDIF
        _closed := TRUE
        _errors:Begin(Spec)
        TRY
            IF _disk != NULL .AND. (Mode == BasicFileMode.Output .OR. Mode == BasicFileMode.Append)
                WriteDiskByte(26)
                FlushSector()
                _disk:SetLength(_position)
                UpdateSize()
                _errors:Clear()
            ELSEIF _serial != NULL .AND. !_serial:Settings:Binary .AND. Mode != BasicFileMode.@@Input .AND. ((INT)GrantedAccess & (INT)FileAccess.Write) != 0
                _serial:WriteByte(26,CancellationToken.None)
                _errors:Clear()
            ENDIF
        FINALLY
            Bytes[Block+6] := 0
            TRY
                _disk?:Dispose()
            FINALLY
                TRY
                    _characterDevice?:Dispose()
                FINALLY
                    _serial?:Dispose()
                END TRY
            END TRY
        END TRY
        IF _disk != NULL
            _errors:Clear()
        ENDIF
    END METHOD

    INTERNAL METHOD SendControl(command AS STRING, cancellation AS CancellationToken) AS VOID
        VAR control := _characterDevice ASTYPE IBasicDeviceControl
        IF control == NULL
            THROW BasicRuntimeException{5}
        ENDIF
        _errors:Begin(Spec)
        control:SendControl(BasicText.Encode(command),cancellation)
        _errors:Clear()
    END METHOD

    INTERNAL METHOD ReceiveControl(cancellation AS CancellationToken) AS STRING
        VAR control := _characterDevice ASTYPE IBasicDeviceControl
        IF control == NULL
            THROW BasicRuntimeException{5}
        ENDIF
        _errors:Begin(Spec)
        VAR result := BasicText.Decode(control:ReceiveControl(cancellation))
        _errors:Clear()
        RETURN result
    END METHOD
END CLASS
