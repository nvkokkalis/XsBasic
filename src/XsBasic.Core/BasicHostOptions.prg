USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
NAMESPACE XsBasic.Core

// The optional printer path is explicit. Without it, printer bytes remain
// in the virtual session spool. Neither host opens a physical printer.
PUBLIC SEALED CLASS BasicHostOptions
    PUBLIC PROPERTY ProgramPath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY PrinterPath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY VideoProfile AS BasicVideoProfile AUTO GET PRIVATE SET := BasicVideoProfile.Ega
    PUBLIC PROPERTY DoubleMath AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY SessionOptions AS BasicSessionOptions AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(args AS STRING[], autoSound := FALSE AS LOGIC)
        VAR index := 0
        VAR videoSpecified := FALSE
        VAR videoMemoryKiB := 0
        VAR fileCount := BasicSessionOptions.DefaultFileCount
        VAR recordLength := BasicSessionOptions.DefaultRecordLength
        VAR filesSpecified := FALSE
        VAR lengthSpecified := FALSE
        VAR staticSpecified := FALSE
        VAR mounts := Dictionary<CHAR,STRING>{}
        VAR defaultDrive := ' '
        VAR serialBufferSize := 256
        VAR serialSizeSpecified := FALSE
        VAR serialEndpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        VAR soundMode := "auto"
        VAR soundSpecified := FALSE
        VAR joysticks := FALSE
        LOCAL shellService := NULL AS IBasicShellService?
        DO WHILE index < args:Length
            VAR argument := args[index]
            IF argument == "--double" .OR. String.Equals(argument,"/D",StringComparison.OrdinalIgnoreCase)
                IF DoubleMath
                    THROW ArgumentException{"Use --double or /D once."}
                ENDIF
                DoubleMath := TRUE
            ELSEIF argument == "--max-files" .OR. argument:StartsWith("/F:",StringComparison.OrdinalIgnoreCase)
                IF filesSpecified
                    THROW ArgumentException{"Use --max-files or /F once."}
                ENDIF
                IF argument == "--max-files"
                    index++
                    IF index == args:Length
                        THROW ArgumentException{"Missing maximum file number."}
                    ENDIF
                    argument := args[index]
                ELSE
                    argument := argument:Substring(3)
                ENDIF
                fileCount := ParseLimit(argument)
                filesSpecified := TRUE
            ELSEIF argument == "--max-reclen" .OR. argument:StartsWith("/S:",StringComparison.OrdinalIgnoreCase)
                IF lengthSpecified
                    THROW ArgumentException{"Use --max-reclen or /S once."}
                ENDIF
                IF argument == "--max-reclen"
                    index++
                    IF index == args:Length
                        THROW ArgumentException{"Missing maximum record length."}
                    ENDIF
                    argument := args[index]
                ELSE
                    argument := argument:Substring(3)
                ENDIF
                recordLength := ParseLimit(argument)
                lengthSpecified := TRUE
            ELSEIF String.Equals(argument,"/I",StringComparison.OrdinalIgnoreCase)
                IF staticSpecified
                    THROW ArgumentException{"Use /I once."}
                ENDIF
                // GW-BASIC 3.23 already allocates the file workspace statically.
                staticSpecified := TRUE
            ELSEIF argument == "--mount"
                index++
                IF index == args:Length .OR. args[index]:Length < 3 .OR. args[index][1] != '=' .OR. !mounts:TryAdd(Char.ToUpperInvariant(args[index][0]),args[index]:Substring(2))
                    THROW ArgumentException{"Use --mount A=directory once per drive."}
                ENDIF
            ELSEIF argument == "--drive"
                index++
                IF index == args:Length .OR. defaultDrive != ' ' .OR. args[index]:Length != 1
                    THROW ArgumentException{"Use --drive followed by one drive letter."}
                ENDIF
                defaultDrive := args[index][0]
            ELSEIF argument == "--serial-buffer-size" .OR. argument:StartsWith("/C:",StringComparison.OrdinalIgnoreCase)
                IF serialSizeSpecified
                    THROW ArgumentException{"Use --serial-buffer-size or /C once."}
                ENDIF
                IF argument == "--serial-buffer-size"
                    index++
                    IF index == args:Length
                        THROW ArgumentException{"Missing receive buffer size."}
                    ENDIF
                    argument := args[index]
                ELSE
                    argument := argument:Substring(3)
                ENDIF
                serialBufferSize := ParseLimit(argument)
                serialSizeSpecified := TRUE
            ELSEIF argument == "--com1" .OR. argument == "--com2"
                VAR portNumber := IIF(argument == "--com1",1,2)
                index++
                IF index == args:Length .OR. !serialEndpoints:TryAdd(portNumber,ParseSerialEndpoint(args[index]))
                    THROW ArgumentException{"Configure each COM port once, using loopback or port:COMn."}
                ENDIF
            ELSEIF argument == "--sound"
                index++
                IF index == args:Length .OR. soundSpecified
                    THROW ArgumentException{"Use --sound once, followed by auto, on or off."}
                ENDIF
                soundMode := args[index]:ToLowerInvariant()
                IF soundMode != "auto" .AND. soundMode != "on" .AND. soundMode != "off"
                    THROW ArgumentException{"Use --sound auto, on or off."}
                ENDIF
                soundSpecified := TRUE
            ELSEIF argument == "--joysticks"
                joysticks := TRUE
            ELSEIF argument == "--shell"
                index++
                IF index == args:Length .OR. shellService != NULL .OR. String.IsNullOrWhiteSpace(args[index])
                    THROW ArgumentException{"Use --shell once, followed by a command interpreter path."}
                ENDIF
                shellService := BasicWindowsShell{args[index]}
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
                THROW ArgumentException{"Usage: XsBasic [program.bas] [--double] [--video ega|ega-mono|cga|mda] [--video-memory 64|128|256] [--printer spool.prn] [--max-files n] [--max-reclen n] [--mount A=directory] [--drive A] [--shell cmd.exe] [--serial-buffer-size n] [--com1 loopback|port:COMn] [--com2 loopback|port:COMn] [--sound auto|on|off] [--joysticks]"}
            ENDIF
            index++
        ENDDO
        IF videoMemoryKiB != 0
            VideoProfile := BasicVideoProfile.Parse(VideoProfile:Name,videoMemoryKiB)
        ENDIF
        LOCAL audioFactory := NULL AS Func<IBasicAudioSink>?
        IF soundMode == "on" .OR. (soundMode == "auto" .AND. autoSound)
            VAR required := soundMode == "on"
            audioFactory := { => BasicWindowsAudioSink{required} }
        ENDIF
        LOCAL joystickFactory := NULL AS Func<IBasicJoystickSource>?
        IF joysticks
            joystickFactory := { => BasicWindowsJoystickSource{} }
        ENDIF
        SessionOptions := BasicSessionOptions{fileCount,recordLength,mounts,defaultDrive,shellService,BasicPeripheralOptions{NULL,NULL,serialBufferSize,serialEndpoints,audioFactory,NULL,joystickFactory}}
        IF ProgramPath != NULL .AND. PrinterPath != NULL .AND. String.Equals(Path.GetFullPath(ProgramPath),Path.GetFullPath(PrinterPath),StringComparison.OrdinalIgnoreCase)
            THROW ArgumentException{"The printer spool must be a different file from the BASIC program."}
        ENDIF
    END CONSTRUCTOR

    PRIVATE STATIC METHOD ParseSerialEndpoint(text AS STRING) AS Func<BasicSerialSettings,INT,IBasicSerialEndpoint>
        IF String.Equals(text,"loopback",StringComparison.OrdinalIgnoreCase)
            RETURN { settings,capacity => BasicLoopbackSerialEndpoint{capacity} }
        ENDIF
        IF text:StartsWith("port:COM",StringComparison.OrdinalIgnoreCase) .AND. Int32.TryParse(text:Substring(8),NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR portNumber) .AND. portNumber > 0 .AND. portNumber <= 65535
            VAR portName := "COM"+portNumber:ToString(CultureInfo.InvariantCulture)
            RETURN { settings,capacity => BasicWindowsSerialEndpoint{portName,settings,capacity} }
        ENDIF
        THROW ArgumentException{"Use loopback or port:COMn for a serial endpoint."}
    END METHOD

    PRIVATE STATIC METHOD ParseLimit(text AS STRING) AS INT
        TRY
            IF text:StartsWith("&H",StringComparison.OrdinalIgnoreCase)
                RETURN Convert.ToInt32(text:Substring(2),16)
            ELSEIF text:StartsWith("&O",StringComparison.OrdinalIgnoreCase)
                RETURN Convert.ToInt32(text:Substring(2),8)
            ENDIF
            RETURN Int32.Parse(text,NumberStyles.Integer,CultureInfo.InvariantCulture)
        CATCH ex AS Exception WHEN ex IS FormatException .OR. ex IS OverflowException .OR. ex IS ArgumentException
            THROW ArgumentException{"Invalid numeric file configuration."}
        END TRY
    END METHOD

    PUBLIC METHOD OpenPrinterStream() AS Stream?
        IF PrinterPath == NULL
            RETURN NULL
        ENDIF
        RETURN FileStream{PrinterPath,FileMode.Append,FileAccess.Write,FileShare.Read}
    END METHOD
END CLASS
