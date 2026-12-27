USING System
USING System.IO
NAMESPACE XsBasic.Core

// Offsets are relative to the mode byte returned by VARPTR(#n).
// Microsoft GW-BASIC User's Guide Table 7 and MSDOSU's FDB layout.
INTERNAL ENUM BasicFileByteField
    Mode := 0
    FcbDrive := 1
    OriginalCount := 41
    RemainingCount := 42
    FileEncoding := 43
    BackedUpByte := 44
    Device := 46
    Width := 47
    Position := 48
    Flags := 49
    OutputPosition := 50
END ENUM

INTERNAL ENUM BasicFileWordField
    FileSizeLow := 17
    FileSizeHigh := 19
    CurrentLocation := 39
    VariableRecordLength := 179
    PhysicalRecord := 181
    LogicalRecord := 183
    DiskOutputPosition := 186
END ENUM

INTERNAL SEALED CLASS BasicFileControlBlock
    INTERNAL CONST PrefixSize := 6 AS INT
    INTERNAL CONST NumberOffset := 1 AS INT
    INTERNAL CONST PhysicalSectorSize := 128 AS INT
    INTERNAL CONST SectorOffset := 51 AS INT
    INTERNAL CONST FieldOffset := 188 AS INT
    INTERNAL CONST FixedSize := PrefixSize+FieldOffset AS INT
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _blockAddress AS INT
    INTERNAL PROPERTY Pointer AS INT => _blockAddress+PrefixSize
    INTERNAL PROPERTY Bytes AS BYTE[] => _memory:Bytes
    INTERNAL PROPERTY SectorAddress AS INT => Pointer+SectorOffset
    INTERNAL PROPERTY RecordAddress AS INT => Pointer+FieldOffset

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment, number AS INT)
        _memory := memory
        _blockAddress := memory:Options:FileBlock(number)
    END CONSTRUCTOR

    INTERNAL METHOD InitializeNumber(number AS INT) AS VOID
        Bytes[_blockAddress+NumberOffset] := (BYTE)number
    END METHOD

    INTERNAL METHOD Initialize(number AS INT, spec AS BasicFileSpec, mode AS BasicFileMode, recordLength AS INT) AS VOID
        Array.Clear(Bytes,_blockAddress,FixedSize+_memory:Options:MaxRecordLength)
        InitializeNumber(number)
        // The later published guest layout uses 16 for an append file.
        SetByte(BasicFileByteField.Mode,IIF(mode == BasicFileMode.Append,16,(INT)mode))
        SetByte(BasicFileByteField.Width,255)
        SetWord(BasicFileWordField.VariableRecordLength,recordLength)
        SetByte(BasicFileByteField.Device,DeviceCode(spec))
        IF spec:Device == BasicFileDevice.Disk
            SetByte(BasicFileByteField.FcbDrive,IIF(spec:Drive == ' ',0,(INT)spec:Drive-(INT)'A'+1))
            VAR name := BasicDosFileSystem.DosName(Path.GetFileName(spec:HostPath)) ?? ""
            VAR padded := Path.GetFileNameWithoutExtension(name):PadRight(8)+Path.GetExtension(name):TrimStart('.'):PadRight(3)
            Array.Copy(BasicText.Encode(padded),0,Bytes,Pointer+2,11)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD DeviceCode(spec AS BasicFileSpec) AS INT
        SWITCH spec:Device
        CASE BasicFileDevice.Disk
            RETURN IIF(spec:Drive == ' ',0,(INT)spec:Drive-(INT)'A')
        CASE BasicFileDevice.Keyboard
            RETURN 255
        CASE BasicFileDevice.Screen
            RETURN 254
        CASE BasicFileDevice.Printer1
            RETURN 253
        CASE BasicFileDevice.Serial1
            RETURN 251
        CASE BasicFileDevice.Serial2
            RETURN 250
        CASE BasicFileDevice.Printer2
            RETURN 249
        CASE BasicFileDevice.Printer3
            RETURN 248
        END SWITCH
        // The published device table has no entry for the hosted DOS
        // console-output, NUL or registered virtual device models.
        RETURN 0
    END METHOD

    INTERNAL METHOD ReadByte(field AS BasicFileByteField) AS INT
        RETURN Bytes[Pointer+(INT)field]
    END METHOD

    INTERNAL METHOD SetByte(field AS BasicFileByteField, fieldValue AS INT) AS VOID
        Bytes[Pointer+(INT)field] := (BYTE)(fieldValue & 255)
    END METHOD

    INTERNAL METHOD SetWord(field AS BasicFileWordField, fieldValue AS INT64) AS VOID
        BasicValueBytes.WriteWord(Bytes,Pointer+(INT)field,(INT)(fieldValue & 65535))
    END METHOD

    INTERNAL METHOD SetPosition(column AS INT) AS VOID
        SetByte(BasicFileByteField.Position,column)
        SetByte(BasicFileByteField.OutputPosition,column)
    END METHOD

    INTERNAL METHOD SetSectorCounts(originalCount AS INT, remainingCount AS INT) AS VOID
        SetByte(BasicFileByteField.OriginalCount,originalCount)
        SetByte(BasicFileByteField.RemainingCount,remainingCount)
    END METHOD

    INTERNAL METHOD Backup(character AS INT) AS VOID
        SetByte(BasicFileByteField.BackedUpByte,character)
        SetByte(BasicFileByteField.Flags,ReadByte(BasicFileByteField.Flags) | 128)
    END METHOD

    INTERNAL METHOD ClearBackup() AS VOID
        SetByte(BasicFileByteField.Flags,ReadByte(BasicFileByteField.Flags) & 127)
    END METHOD

    INTERNAL METHOD MarkClosed() AS VOID
        SetByte(BasicFileByteField.Mode,0)
    END METHOD
END CLASS
