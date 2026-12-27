USING System
USING System.IO
NAMESPACE XsBasic.Core

// The optional printer path is explicit. Without it, printer bytes remain
// in the virtual session spool. Neither host opens a physical printer.
PUBLIC SEALED CLASS BasicHostOptions
    PUBLIC PROPERTY ProgramPath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY PrinterPath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY VideoProfile AS BasicVideoProfile AUTO GET PRIVATE SET := BasicVideoProfile.Ega
    PUBLIC PROPERTY DoubleMath AS LOGIC AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(args AS STRING[])
        VAR index := 0
        VAR videoSpecified := FALSE
        VAR videoMemoryKiB := 0
        DO WHILE index < args:Length
            VAR argument := args[index]
            IF argument == "--double" .OR. String.Equals(argument,"/D",StringComparison.OrdinalIgnoreCase)
                IF DoubleMath
                    THROW ArgumentException{"Use --double or /D once."}
                ENDIF
                DoubleMath := TRUE
            ELSEIF argument == "--printer"
                index++
                IF index == args:Length .OR. PrinterPath != NULL .OR. String.IsNullOrWhiteSpace(args[index])
                    THROW ArgumentException{"Use --printer followed by a spool file path."}
                ENDIF
                PrinterPath := args[index]
            ELSEIF argument == "--video"
                index++
                IF index == args:Length .OR. videoSpecified
                    THROW ArgumentException{"Use --video once, followed by an adapter profile name."}
                ENDIF
                VideoProfile := BasicVideoProfile.Parse(args[index])
                videoSpecified := TRUE
            ELSEIF argument == "--video-memory"
                index++
                IF index == args:Length .OR. videoMemoryKiB != 0 .OR. !Int32.TryParse(args[index],OUT videoMemoryKiB) .OR. videoMemoryKiB == 0
                    THROW ArgumentException{"Use --video-memory once, followed by 64, 128 or 256 KiB."}
                ENDIF
            ELSEIF ProgramPath == NULL .AND. !argument:StartsWith("--",StringComparison.Ordinal)
                ProgramPath := argument
            ELSE
                THROW ArgumentException{"Usage: XsBasic [program.bas] [--double] [--video ega|ega-mono|cga|mda] [--video-memory 64|128|256] [--printer spool.prn]"}
            ENDIF
            index++
        ENDDO
        IF videoMemoryKiB != 0
            VideoProfile := BasicVideoProfile.Parse(VideoProfile:Name,videoMemoryKiB)
        ENDIF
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
