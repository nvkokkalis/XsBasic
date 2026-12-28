USING System
USING System.IO
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// MSDOSU FDB fields and I/O buffers live in the guest data segment. Host
// handles remain ordinary managed resources associated with each slot.
INTERNAL SEALED PARTIAL CLASS BasicDataFile IMPLEMENTS IDisposable, IBasicOutputDevice
    PRIVATE CONST SectorSize := BasicFileControlBlock.PhysicalSectorSize AS INT
    PRIVATE INITONLY _header AS BasicFileControlBlock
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
    INTERNAL PROPERTY SectorAddress AS INT => _header:SectorAddress
    INTERNAL PROPERTY RecordAddress AS INT => _header:RecordAddress
    INTERNAL PROPERTY Bytes AS BYTE[] => _header:Bytes
    INTERNAL PROPERTY CodePage AS BasicCodePage => _terminal:CodePage
    PRIVATE PROPERTY BinaryEncoding AS LOGIC => _header:ReadByte(BasicFileByteField.FileEncoding) == 1

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment, number AS INT, spec AS BasicFileSpec, mode AS BasicFileMode, requestedAccess AS FileAccess, recordLength AS INT, disk AS BasicDiskHandle?, terminal AS BasicTextTerminal, printers AS BasicPrinters, errors AS BasicDosErrors, characterDevice := NULL AS IBasicCharacterDevice?, serialConnection := NULL AS BasicSerialConnection?)
        _header := BasicFileControlBlock{memory,number}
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
        _header:Initialize(number,spec,mode,recordLength)
        IF spec:Device == BasicFileDevice.Screen
            _header:SetByte(BasicFileByteField.Width,terminal:Width)
            _header:SetPosition(terminal:Column)
        ELSEIF IsPrinter
            _header:SetByte(BasicFileByteField.Width,Printer:Width)
            _header:SetPosition(Printer:Column)
            _header:SetByte(BasicFileByteField.FileEncoding,IIF(spec:DeviceOptions == "BIN",1,0))
        ELSEIF _serial != NULL
            _header:SetByte(BasicFileByteField.Width,_serial:Width)
            _header:SetPosition(_serial:Column)
            _header:SetByte(BasicFileByteField.FileEncoding,IIF(_serial:Settings:Binary,1,0))
        ENDIF
        IF spec:Device == BasicFileDevice.Disk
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
        _header:SetWord(BasicFileWordField.FileSizeLow,length)
        _header:SetWord(BasicFileWordField.FileSizeHigh,length >> 16)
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
        _header:SetByte(BasicFileByteField.OriginalCount,_sectorCount)
    END METHOD

    INTERNAL METHOD MarkBinary() AS VOID
        _header:SetByte(BasicFileByteField.FileEncoding,1)
    END METHOD

    INTERNAL METHOD MarkAscii() AS VOID
        _header:SetByte(BasicFileByteField.FileEncoding,0)
    END METHOD

    INTERNAL METHOD ReadProgramBytes(maximumBinaryBytes AS INT, cancellation AS CancellationToken, asciiOnly AS LOGIC) AS BYTE[]
        _errors:Begin(Spec)
        LOCAL first AS INT
        IF _disk != NULL
            VAR marker := BYTE[]{1}
            first := IIF(_disk:ReadAt(0,marker,0,1) == 0,-1,(INT)marker[0])
        ELSE
            first := ReadByte(cancellation,FALSE,TRUE)
        ENDIF
        IF first < 0
            _errors:Clear()
            RETURN Array.Empty<BYTE>()
        ENDIF
        VAR binaryProgram := first == 0xFF .OR. first == 0xFE
        IF binaryProgram
            // DSKCOM OKGET2 rejects MERGE on the marker alone. FSTLOD
            // sets F_CODE before reading the rest of a binary program.
            IF asciiOnly
                THROW BasicRuntimeException{54}
            ENDIF
            MarkBinary()
        ELSE
            // MAINGO/SCDASC overrides the device's initial BIN setting.
            MarkAscii()
        ENDIF
        IF _disk != NULL
            cancellation.ThrowIfCancellationRequested()
            IF _disk:Length > Int32.MaxValue
                THROW BasicRuntimeException{7}
            ENDIF
            VAR result := BYTE[]{Math.Max(1,(INT)_disk:Length)}
            result[0] := (BYTE)first
            VAR count := 1+_disk:ReadAt(1,result,1,result:Length-1)
            IF count != result:Length
                Array.Resize<BYTE>(REF result,count)
            ENDIF
            _errors:Clear()
            RETURN result
        ENDIF
        VAR content := List<BYTE>{}
        content:Add((BYTE)first)
        LOCAL character := first AS INT
        DO WHILE binaryProgram .OR. character != 26
            character := ReadByte(cancellation,FALSE,!binaryProgram)
            IF character < 0
                EXIT
            ENDIF
            IF binaryProgram .AND. content:Count >= maximumBinaryBytes
                THROW BasicRuntimeException{7}
            ENDIF
            content:Add((BYTE)character)
        ENDDO
        RETURN content:ToArray()
    END METHOD

    INTERNAL METHOD WriteProgramBytes(content AS BYTE[], binary AS LOGIC, cancellation AS CancellationToken) AS VOID
        RequireWrite()
        IF binary
            MarkBinary()
        ELSE
            MarkAscii()
        ENDIF
        VAR count := content:Length
        // The disk codec ends with a DOS EOF byte. Device close routines
        // supply their own terminator only when applicable.
        IF count > 0 .AND. content[count-1] == 26
            count--
        ENDIF
        FOR VAR index := 0 UPTO count-1
            cancellation.ThrowIfCancellationRequested()
            WriteSequentialByte(content[index],cancellation)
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
            ELSEIF _serial != NULL .AND. !BinaryEncoding .AND. Mode != BasicFileMode.@@Input .AND. ((INT)GrantedAccess & (INT)FileAccess.Write) != 0
                _serial:WriteByte(26,CancellationToken.None)
                _errors:Clear()
            ENDIF
        FINALLY
            _header:MarkClosed()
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
        control:SendControl(CodePage:Encode(command),cancellation)
        _errors:Clear()
    END METHOD

    INTERNAL METHOD ReceiveControl(cancellation AS CancellationToken) AS STRING
        VAR control := _characterDevice ASTYPE IBasicDeviceControl
        IF control == NULL
            THROW BasicRuntimeException{5}
        ENDIF
        _errors:Begin(Spec)
        VAR result := CodePage:Decode(control:ReceiveControl(cancellation))
        _errors:Clear()
        RETURN result
    END METHOD
END CLASS
