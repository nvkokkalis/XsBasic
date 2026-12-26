USING System
USING System.IO
NAMESPACE XsBasic.Core

// The optional printer path is explicit. Without it, printer bytes remain
// in the virtual session spool. Neither host opens a physical printer.
PUBLIC SEALED CLASS BasicHostOptions
    PUBLIC PROPERTY ProgramPath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY PrinterPath AS STRING? AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(args AS STRING[])
        VAR index := 0
        DO WHILE index < args:Length
            VAR argument := args[index]
            IF argument == "--printer"
                index++
                IF index == args:Length .OR. PrinterPath != NULL .OR. String.IsNullOrWhiteSpace(args[index])
                    THROW ArgumentException{"Use --printer followed by a spool file path."}
                ENDIF
                PrinterPath := args[index]
            ELSEIF ProgramPath == NULL .AND. !argument:StartsWith("--",StringComparison.Ordinal)
                ProgramPath := argument
            ELSE
                THROW ArgumentException{"Usage: XsBasic [program.bas] [--printer spool.prn]"}
            ENDIF
            index++
        ENDDO
        IF ProgramPath != NULL .AND. PrinterPath != NULL .AND. String.Equals(Path.GetFullPath(ProgramPath),Path.GetFullPath(PrinterPath),StringComparison.OrdinalIgnoreCase)
            THROW ArgumentException{"The printer spool must be a different file from the BASIC program."}
        ENDIF
    END CONSTRUCTOR

    PUBLIC METHOD OpenPrinterStream() AS Stream?
        IF PrinterPath == NULL
            RETURN NULL
        ENDIF
        RETURN FileStream{PrinterPath,FileMode.Append,FileAccess.Write,FileShare.Read}
    END METHOD
END CLASS
