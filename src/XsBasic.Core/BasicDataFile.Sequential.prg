USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicDataFile
    PRIVATE _sectorStart AS INT64
    PRIVATE _sectorCount AS INT
    PRIVATE _location AS INT64
    PRIVATE _recordPosition AS INT
    PRIVATE _lastRecord := 0 AS INT64
    PRIVATE _randomEof := FALSE AS LOGIC
    PRIVATE _logicalEof AS LOGIC
    PRIVATE _lookahead := -1 AS INT
    PRIVATE _keyboardSecond := -1 AS INT
    PRIVATE _skipKeyboardLf AS LOGIC
    PRIVATE _skipSerialLf AS LOGIC

    PRIVATE PROPERTY IsPrinter AS LOGIC => Spec:Device >= BasicFileDevice.Printer1 .AND. Spec:Device <= BasicFileDevice.Printer3
    INTERNAL PROPERTY IsSerial AS LOGIC => _serial != NULL
    PRIVATE PROPERTY IsRawSerialOutput AS LOGIC => IsSerial .AND. _serial:Settings:RawOutput .AND. BinaryEncoding
    PRIVATE PROPERTY Printer AS BasicPrinterSpool => _printers:GetPort((INT)Spec:Device-(INT)BasicFileDevice.Printer1+1)
    PUBLIC PROPERTY Width AS INT => IIF(_header:ReadByte(BasicFileByteField.Width) == 0,255,_header:ReadByte(BasicFileByteField.Width))
    PUBLIC PROPERTY Column AS INT
        GET
            IF Spec:Device == BasicFileDevice.Screen
                RETURN _terminal:Column
            ELSEIF IsPrinter
                RETURN Printer:Column
            ELSEIF IsSerial
                RETURN _serial:Column
            ELSEIF Spec:Device == BasicFileDevice.ConsoleOutput
                RETURN 0
            ENDIF
            RETURN _header:ReadByte(BasicFileByteField.OutputPosition)
        END GET
    END PROPERTY

    INTERNAL METHOD SetWidth(columns AS INT) AS VOID
        IF columns < 1 .OR. columns > 255
            THROW BasicRuntimeException{5}
        ENDIF
        _header:SetByte(BasicFileByteField.Width,columns)
    END METHOD

    INTERNAL METHOD RequireRead() AS VOID
        IF IsPrinter .OR. (Mode != BasicFileMode.@@Input .AND. Mode != BasicFileMode.Random)
            THROW BasicRuntimeException{54}
        ENDIF
        IF (Mode != BasicFileMode.Random .OR. IsSerial) .AND. ((INT)GrantedAccess & (INT)FileAccess.Read) == 0
            THROW BasicRuntimeException{75}
        ENDIF
    END METHOD

    INTERNAL METHOD RequireWrite() AS VOID
        IF Mode == BasicFileMode.@@Input
            THROW BasicRuntimeException{54}
        ENDIF
        IF (Mode != BasicFileMode.Random .OR. IsSerial) .AND. ((INT)GrantedAccess & (INT)FileAccess.Write) == 0
            THROW BasicRuntimeException{75}
        ENDIF
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        WriteText(text,CancellationToken.None)
    END METHOD

    INTERNAL METHOD WriteText(text AS STRING, cancellation AS CancellationToken) AS VOID
        RequireWrite()
        FOREACH character AS BYTE IN BasicText.Encode(text)
            cancellation.ThrowIfCancellationRequested()
            WriteSequentialByte(character,cancellation)
        NEXT
    END METHOD

    PRIVATE METHOD WriteSequentialByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        IF Spec:Device != BasicFileDevice.Screen .AND. !IsPrinter .AND. !IsRawSerialOutput .AND. character >= 32 .AND. Width != 255 .AND. Column >= Width
            NewLine(cancellation)
        ENDIF
        WriteByte(character,cancellation)
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        NewLine(CancellationToken.None)
    END METHOD

    INTERNAL METHOD NewLine(cancellation AS CancellationToken) AS VOID
        RequireWrite()
        WriteByte(13,cancellation)
        WriteByte(10,cancellation)
    END METHOD

    PRIVATE METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        _errors:Begin(Spec)
        SWITCH Spec:Device
        CASE BasicFileDevice.Disk
        CASE BasicFileDevice.NullDevice
            IF Mode == BasicFileMode.Random
                Bytes[RecordAddress+NextRecordByte()] := character
            ELSEIF _disk != NULL
                WriteDiskByte(character)
            ENDIF
        CASE BasicFileDevice.Screen
            _terminal:WriteScreenFileByte(character,Width)
        CASE BasicFileDevice.ConsoleOutput
            IF character != 255
                _terminal:WriteRawConsole(<BYTE>{character})
            ENDIF
        CASE BasicFileDevice.Printer1
        CASE BasicFileDevice.Printer2
        CASE BasicFileDevice.Printer3
            Printer:WriteFileByte(character,Width,BinaryEncoding,Mode == BasicFileMode.Random .AND. Width == 255)
        CASE BasicFileDevice.CustomDevice
            IF Mode == BasicFileMode.Random
                Bytes[RecordAddress+NextRecordByte()] := character
            ELSE
                _characterDevice:WriteByte(character,cancellation)
                _errors:Clear()
            ENDIF
        CASE BasicFileDevice.Serial1
        CASE BasicFileDevice.Serial2
            // COMSOT requires explicit BIN as well as a binary file code
            // to bypass the formatted serial output routine.
            IF IsRawSerialOutput
                _serial:WriteByte(character,cancellation)
            ELSE
                _serial:WriteFormattedByte(character,cancellation)
            ENDIF
            _errors:Clear()
        OTHERWISE
            THROW BasicRuntimeException{54}
        END SWITCH
        IF Spec:Device == BasicFileDevice.Screen .OR. IsPrinter .OR. IsSerial
            _header:SetPosition(Column)
        ELSEIF character == 13
            _header:SetPosition(0)
        ELSEIF character >= 32
            _header:SetPosition(_header:ReadByte(BasicFileByteField.OutputPosition)+1)
        ENDIF
    END METHOD

    PRIVATE METHOD WriteDiskByte(character AS BYTE) AS VOID
        IF _sectorCount == SectorSize
            FlushSector()
            _sectorStart := _position
            _sectorCount := 0
            Array.Clear(Bytes,SectorAddress,SectorSize)
        ENDIF
        Bytes[SectorAddress+_sectorCount] := character
        _sectorCount++
        _position++
        IF _sectorCount == SectorSize
            _location++
        ENDIF
        _header:SetByte(BasicFileByteField.OriginalCount,_sectorCount)
        UpdateLocation()
    END METHOD

    PRIVATE METHOD FlushSector() AS VOID
        IF _sectorCount > 0
            _errors:Begin(Spec)
            _disk:WriteAt(_sectorStart,Bytes,SectorAddress,_sectorCount)
            UpdateSize()
            _errors:Clear()
        ENDIF
    END METHOD

    PRIVATE METHOD FillInputSector() AS VOID
        _errors:Begin(Spec)
        _sectorStart := _position
        Array.Clear(Bytes,SectorAddress,SectorSize)
        _sectorCount := _disk:ReadAt(_sectorStart,Bytes,SectorAddress,SectorSize)
        _errors:Clear()
        _location++
        _header:SetSectorCounts(_sectorCount,_sectorCount)
        UpdateLocation()
    END METHOD

    PRIVATE METHOD UpdateLocation() AS VOID
        _header:SetWord(BasicFileWordField.CurrentLocation,_location)
    END METHOD

    PRIVATE METHOD NextRecordByte() AS INT
        IF _recordPosition >= RecordLength
            THROW BasicRuntimeException{50}
        ENDIF
        VAR position := _recordPosition
        _recordPosition++
        _header:SetWord(BasicFileWordField.DiskOutputPosition,_recordPosition)
        RETURN position
    END METHOD

    PRIVATE METHOD ReadDiskByte() AS INT
        IF Mode == BasicFileMode.Random
            RETURN Bytes[RecordAddress+NextRecordByte()]
        ENDIF
        IF _disk == NULL .OR. _sectorCount == 0
            RETURN -1
        ENDIF
        IF _position >= _sectorStart+_sectorCount
            FillInputSector()
            IF _sectorCount == 0
                RETURN -1
            ENDIF
        ENDIF
        VAR character := Bytes[SectorAddress+(INT)(_position-_sectorStart)]
        _position++
        _header:SetByte(BasicFileByteField.RemainingCount,(INT)(_sectorStart+_sectorCount-_position))
        RETURN character
    END METHOD

    PRIVATE METHOD ReadKeyboardByte(cancellation AS CancellationToken, fixedLength AS LOGIC) AS INT
        IF _keyboardSecond >= 0
            VAR second := _keyboardSecond
            _keyboardSecond := -1
            RETURN second
        ENDIF
        VAR key := _terminal:ReadFileKey(cancellation)
        IF _skipKeyboardLf
            _skipKeyboardLf := FALSE
            IF key != NULL .AND. !key:IsExtended .AND. key:CharacterCode == 10
                key := _terminal:ReadFileKey(cancellation)
            ENDIF
        ENDIF
        IF key == NULL
            RETURN -1
        ENDIF
        IF !key:IsExtended
            RETURN key:CharacterCode
        ENDIF
        IF fixedLength
            RETURN 0
        ENDIF
        VAR control := BasicKeyMap.EditorCode(key)
        _keyboardSecond := IIF(control < 0,(INT)key:ExtendedCode,control)
        RETURN 255
    END METHOD

    INTERNAL METHOD SkipKeyboardLineFeed() AS VOID
        _skipKeyboardLf := TRUE
    END METHOD

    INTERNAL METHOD SkipSerialLineFeed() AS VOID
        _skipSerialLf := TRUE
    END METHOD

    INTERNAL METHOD ReadByte(cancellation AS CancellationToken, fixedLength AS LOGIC, preserveTextEof := FALSE AS LOGIC) AS INT
        RequireRead()
        cancellation.ThrowIfCancellationRequested()
        IF _lookahead >= 0
            IF IsSerial
                _serial:CheckReceiveFaults()
            ENDIF
            RETURN TakeLookahead()
        ENDIF
        IF _logicalEof
            RETURN -1
        ENDIF
        LOCAL character AS INT
        IF Spec:Device == BasicFileDevice.Keyboard
            character := ReadKeyboardByte(cancellation,fixedLength)
        ELSEIF IsSerial
            _errors:Begin(Spec)
            character := _serial:ReadByte(cancellation)
            IF _skipSerialLf
                _skipSerialLf := FALSE
                IF character == 10
                    character := _serial:ReadByte(cancellation)
                ENDIF
            ENDIF
            _errors:Clear()
        ELSEIF Spec:Device == BasicFileDevice.CustomDevice .AND. Mode != BasicFileMode.Random
            _errors:Begin(Spec)
            character := _characterDevice:ReadByte(cancellation)
            _errors:Clear()
        ELSE
            character := ReadDiskByte()
        ENDIF
        IF (character == 26 .AND. (!BinaryEncoding .OR. Spec:Device == BasicFileDevice.Keyboard)) .OR. character < 0
            _logicalEof := TRUE
            _header:SetSectorCounts(0,0)
            // The program codec also needs to distinguish a DOS Ctrl+Z
            // terminator from physical exhaustion of a modern text stream.
            RETURN IIF(preserveTextEof .AND. character == 26,26,-1)
        ENDIF
        RETURN character
    END METHOD

    PRIVATE METHOD TakeLookahead() AS INT
        VAR pending := _lookahead
        _lookahead := -1
        _header:ClearBackup()
        RETURN pending
    END METHOD

    INTERNAL METHOD Pushback(character AS INT) AS VOID
        IF character >= 0
            _lookahead := character
            _header:Backup(character)
        ENDIF
    END METHOD

    INTERNAL METHOD ReadFixed(count AS INT, cancellation AS CancellationToken) AS STRING
        VAR result := BYTE[]{count}
        FOR VAR index := 0 UPTO count-1
            VAR character := ReadByte(cancellation,TRUE)
            IF character < 0
                THROW BasicRuntimeException{62}
            ENDIF
            result[index] := (BYTE)character
        NEXT
        RETURN BasicText.Decode(result)
    END METHOD

    INTERNAL METHOD AtEof(cancellation AS CancellationToken) AS LOGIC
        IF IsSerial
            RequireRead()
            IF BinaryEncoding
                RETURN Location() == 0
            ENDIF
        ENDIF
        IF Mode == BasicFileMode.Random .AND. !IsSerial
            // GIO86 EOF checks a backed-up byte before the file EOF flag.
            // Sequential reads of a random record can encounter Ctrl+Z.
            RETURN _lookahead < 0 .AND. (_randomEof .OR. _logicalEof)
        ENDIF
        RequireRead()
        VAR alreadyBuffered := _lookahead >= 0
        VAR character := ReadByte(cancellation,FALSE)
        IF Spec:Device == BasicFileDevice.Keyboard .AND. !alreadyBuffered .AND. character >= 0
            _terminal:WriteScreen(BasicText.Decode(<BYTE>{(BYTE)character}))
        ENDIF
        Pushback(character)
        RETURN character < 0
    END METHOD

    INTERNAL METHOD Location() AS INT64
        IF IsSerial
            RETURN Math.Min(255,_serial:AvailableBytes+IIF(_lookahead >= 0,1,0))
        ENDIF
        IF IsPrinter .OR. Spec:Device == BasicFileDevice.Screen .OR. Spec:Device == BasicFileDevice.ConsoleOutput
            THROW BasicRuntimeException{54}
        ENDIF
        RETURN IIF(Mode == BasicFileMode.Random,_lastRecord,_location)
    END METHOD

    INTERNAL METHOD Length() AS INT64
        IF IsSerial
            RETURN _serial:FreeBytes
        ENDIF
        IF IsPrinter .OR. Spec:Device == BasicFileDevice.Screen .OR. Spec:Device == BasicFileDevice.ConsoleOutput
            THROW BasicRuntimeException{54}
        ENDIF
        IF _disk == NULL
            RETURN 0
        ENDIF
        RETURN IIF(Mode == BasicFileMode.Output .OR. Mode == BasicFileMode.Append,Math.Max(_disk:Length,_position),_disk:Length)
    END METHOD
END CLASS
