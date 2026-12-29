USING System
USING System.Collections.Generic
USING System.Collections.ObjectModel
USING System.IO
NAMESPACE XsBasic.Core

// GW-BASIC 3.23 statically reserves one block for program I/O and one
// for each user file. MSDOSU's sector area and fixed fields use 194 bytes.
PUBLIC SEALED CLASS BasicSessionOptions
    PUBLIC CONST DefaultFileCount := 3 AS INT
    PUBLIC CONST DefaultRecordLength := 128 AS INT
    PUBLIC CONST DefaultMemoryLimit := 65534 AS INT
    PUBLIC CONST DefaultMachineInstructionLimit := 10000000 AS INT64
    INTERNAL CONST WorkspaceSize := 0x0D65 AS INT
    INTERNAL CONST FileHeaderSize := BasicFileControlBlock.FixedSize AS INT
    INTERNAL CONST ModeOffset := BasicFileControlBlock.PrefixSize AS INT
    INTERNAL CONST ActiveParameters := 0x0C00 AS INT
    INTERNAL CONST BuildParameters := 0x0C70 AS INT
    INTERNAL CONST TemporaryStrings := 0x0D00 AS INT
    INTERNAL CONST DefaultOrigin := WorkspaceSize+(DefaultFileCount+1)*(FileHeaderSize+DefaultRecordLength) AS INT

    PUBLIC PROPERTY MaxFiles AS INT AUTO GET
    PUBLIC PROPERTY MaxRecordLength AS INT AUTO GET
    PUBLIC PROPERTY ProgramOrigin AS INT AUTO GET
    PUBLIC PROPERTY MaximumMemory AS INT AUTO GET
    INTERNAL PROPERTY InitialStackSize AS INT AUTO GET
    PUBLIC PROPERTY Mounts AS IReadOnlyDictionary<CHAR,STRING> AUTO GET
    PUBLIC PROPERTY DefaultDrive AS CHAR AUTO GET
    PUBLIC PROPERTY ShellService AS IBasicShellService? AUTO GET
    PUBLIC PROPERTY Peripherals AS BasicPeripheralOptions AUTO GET
    PUBLIC PROPERTY CodePage AS BasicCodePage AUTO GET
    PUBLIC PROPERTY MachineInstructionLimit AS INT64 AUTO GET

    PUBLIC CONSTRUCTOR(maxFiles := DefaultFileCount AS INT, maxRecordLength := DefaultRecordLength AS INT, mounts := NULL AS IReadOnlyDictionary<CHAR,STRING>?, defaultDrive := ' ' AS CHAR, shellService := NULL AS IBasicShellService?, peripherals := NULL AS BasicPeripheralOptions?, maximumMemory := DefaultMemoryLimit AS INT, codePage := NULL AS BasicCodePage?, machineInstructionLimit := DefaultMachineInstructionLimit AS INT64)
        IF maxFiles < 0 .OR. maxFiles > 255
            THROW ArgumentException{"Maximum file number must be between 0 and 255."}
        ENDIF
        IF maxRecordLength < 1 .OR. maxRecordLength > 32767
            THROW ArgumentException{"Maximum record length must be between 1 and 32767."}
        ENDIF
        SELF:MaxFiles := maxFiles
        SELF:MaxRecordLength := maxRecordLength
        IF maximumMemory <= 0 .OR. maximumMemory > DefaultMemoryLimit
            THROW ArgumentException{"Maximum BASIC memory must be between 1 and 65534 bytes."}
        ENDIF
        SELF:MaximumMemory := maximumMemory
        ProgramOrigin := WorkspaceSize+(maxFiles+1)*(FileHeaderSize+maxRecordLength)
        // GWINIT SMLSTK and the later CLEAR reference choose the smaller
        // of 512 bytes and one eighth of memory available to BASIC.
        VAR initialTop := maximumMemory & 65534
        InitialStackSize := Math.Min(512,(initialTop-ProgramOrigin)/8)
        IF InitialStackSize <= 0 .OR. ProgramOrigin+3+InitialStackSize+20 >= initialTop
            THROW ArgumentException{"File buffers leave insufficient BASIC memory."}
        ENDIF
        VAR mapped := Dictionary<CHAR,STRING>{}
        IF mounts != NULL
            FOREACH entry AS KeyValuePair<CHAR,STRING> IN mounts
                VAR letter := Char.ToUpperInvariant(entry:Key)
                IF letter < 'A' .OR. letter > 'Z' .OR. !Directory.Exists(entry:Value) .OR. !mapped:TryAdd(letter,Path.GetFullPath(entry:Value))
                    THROW ArgumentException{"Mount each DOS drive once, using an existing directory."}
                ENDIF
            NEXT
        ENDIF
        SELF:Mounts := ReadOnlyDictionary<CHAR,STRING>{mapped}
        SELF:DefaultDrive := Char.ToUpperInvariant(defaultDrive)
        SELF:ShellService := shellService
        SELF:Peripherals := peripherals ?? BasicPeripheralOptions{}
        SELF:CodePage := codePage ?? BasicCodePage.Default
        IF machineInstructionLimit < 0
            THROW ArgumentException{"The machine instruction limit must be nonnegative."}
        ENDIF
        SELF:MachineInstructionLimit := machineInstructionLimit
        IF SELF:DefaultDrive != ' ' .AND. (SELF:DefaultDrive < 'A' .OR. SELF:DefaultDrive > 'Z')
            THROW ArgumentException{"The default DOS drive must be a letter A through Z."}
        ENDIF
    END CONSTRUCTOR

    INTERNAL METHOD FileBlock(number AS INT) AS INT
        IF number < 0 .OR. number > MaxFiles
            THROW BasicRuntimeException{52}
        ENDIF
        RETURN WorkspaceSize+number*(FileHeaderSize+MaxRecordLength)
    END METHOD

    INTERNAL METHOD FilePointer(number AS INT) AS INT
        IF number == 0
            THROW BasicRuntimeException{52}
        ENDIF
        RETURN FileBlock(number)+ModeOffset
    END METHOD
END CLASS
