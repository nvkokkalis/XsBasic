USING System
NAMESPACE XsBasic.Core

// GW-BASIC 3.23 statically reserves one block for program I/O and one
// for each user file. MSDOSU's sector area and fixed fields use 194 bytes.
PUBLIC SEALED CLASS BasicSessionOptions
    PUBLIC CONST DefaultFileCount := 3 AS INT
    PUBLIC CONST DefaultRecordLength := 128 AS INT
    INTERNAL CONST WorkspaceSize := 0x0D65 AS INT
    INTERNAL CONST FileHeaderSize := 194 AS INT
    INTERNAL CONST ModeOffset := 6 AS INT
    INTERNAL CONST ActiveParameters := 0x0C00 AS INT
    INTERNAL CONST BuildParameters := 0x0C70 AS INT
    INTERNAL CONST TemporaryStrings := 0x0D00 AS INT
    INTERNAL CONST DefaultOrigin := WorkspaceSize+(DefaultFileCount+1)*(FileHeaderSize+DefaultRecordLength) AS INT

    PUBLIC PROPERTY MaxFiles AS INT AUTO GET
    PUBLIC PROPERTY MaxRecordLength AS INT AUTO GET
    PUBLIC PROPERTY ProgramOrigin AS INT AUTO GET

    PUBLIC CONSTRUCTOR(maxFiles := DefaultFileCount AS INT, maxRecordLength := DefaultRecordLength AS INT)
        IF maxFiles < 0 .OR. maxFiles > 255
            THROW ArgumentException{"Maximum file number must be between 0 and 255."}
        ENDIF
        IF maxRecordLength < 1 .OR. maxRecordLength > 32767
            THROW ArgumentException{"Maximum record length must be between 1 and 32767."}
        ENDIF
        SELF:MaxFiles := maxFiles
        SELF:MaxRecordLength := maxRecordLength
        ProgramOrigin := WorkspaceSize+(maxFiles+1)*(FileHeaderSize+maxRecordLength)
        IF ProgramOrigin+3+512+20 >= BasicDataSegment.MaximumMemory
            THROW ArgumentException{"File buffers leave insufficient BASIC memory."}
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
