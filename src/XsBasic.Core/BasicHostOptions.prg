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
    PUBLIC PROPERTY ListCodePages AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY ShowVersion AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY SessionOptions AS BasicSessionOptions AUTO GET PRIVATE SET

    PUBLIC CONSTRUCTOR(args AS STRING[], autoSound := FALSE AS LOGIC)
        VAR index := 0
        VAR videoSpecified := FALSE
        VAR videoMemoryKiB := 0
        VAR fileCount := BasicSessionOptions.DefaultFileCount
        VAR recordLength := BasicSessionOptions.DefaultRecordLength
        VAR maximumMemory := BasicSessionOptions.DefaultMemoryLimit
        VAR machineInstructionLimit := BasicSessionOptions.DefaultMachineInstructionLimit
        VAR machineLimitSpecified := FALSE
        VAR filesSpecified := FALSE
        VAR lengthSpecified := FALSE
        VAR memorySpecified := FALSE
        VAR staticSpecified := FALSE
        VAR mounts := Dictionary<CHAR,STRING>{}
        VAR defaultDrive := ' '
        VAR serialBufferSize := 256
        VAR serialSizeSpecified := FALSE
        VAR serialEndpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        VAR soundMode := "auto"
        VAR soundSpecified := FALSE
        VAR codePage := BasicCodePage.Default
        VAR codePageSpecified := FALSE
        VAR joysticks := FALSE
        LOCAL shellService := NULL AS IBasicShellService?
        DO WHILE index < args:Length
            VAR argument := args[index]
            IF argument == "--list-codepages"
                IF args:Length != 1
                    THROW ArgumentException{"Use --list-codepages by itself."}
                ENDIF
                ListCodePages := TRUE
            ELSEIF argument == "--version"
                IF args:Length != 1
                    THROW ArgumentException{"Use --version by itself."}
                ENDIF
                ShowVersion := TRUE
            ELSEIF argument == "--codepage" .OR. argument:StartsWith("--codepage=",StringComparison.Ordinal) .OR. ;
                argument == "--codepage-file" .OR. argument:StartsWith("--codepage-file=",StringComparison.Ordinal)
                IF codePageSpecified
                    THROW ArgumentException{"Select one code page using --codepage or --codepage-file."}
                ENDIF
                VAR custom := argument:StartsWith("--codepage-file",StringComparison.Ordinal)
                VAR separator := argument:IndexOf('=')
                IF separator >= 0
                    argument := argument:Substring(separator+1)
                ELSE
                    index++
                    IF index == args:Length
                        THROW ArgumentException{"Missing code-page identifier or mapping file."}
                    ENDIF
                    argument := args[index]
                ENDIF
                IF String.IsNullOrWhiteSpace(argument)
                    THROW ArgumentException{"Missing code-page identifier or mapping file."}
                ENDIF
                codePage := IIF(custom,BasicCodePage.LoadMap(argument),BasicCodePage.Parse(argument))
                codePageSpecified := TRUE
            ELSEIF argument == "--double" .OR. String.Equals(argument,"/D",StringComparison.OrdinalIgnoreCase)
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
            ELSEIF argument == "--max-memory" .OR. argument:StartsWith("/M:",StringComparison.OrdinalIgnoreCase)
                IF memorySpecified
                    THROW ArgumentException{"Use --max-memory or /M once."}
                ENDIF
                IF argument == "--max-memory"
                    index++
                    IF index == args:Length
                        THROW ArgumentException{"Missing BASIC memory limit."}
                    ENDIF
                    argument := args[index]
                ELSE
                    argument := argument:Substring(3)
                ENDIF
                maximumMemory := ParseMemoryLimit(argument)
                memorySpecified := TRUE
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
            ELSEIF argument == "--machine-instruction-limit"
                index++
                IF index == args:Length .OR. machineLimitSpecified .OR. !Int64.TryParse(args[index],NumberStyles.None,CultureInfo.InvariantCulture,OUT machineInstructionLimit)
                    THROW ArgumentException{"Use --machine-instruction-limit once, followed by a nonnegative integer."}
                ENDIF
                machineLimitSpecified := TRUE
            ELSEIF ProgramPath == NULL .AND. !argument:StartsWith("--",StringComparison.Ordinal)
                ProgramPath := argument
            ELSE
                THROW ArgumentException{"Usage: XsBasic [program.bas] [--codepage id | --codepage-file mapping.ucp] [--double] [--video ega|ega-mono|cga|mda] [--video-memory 64|128|256] [--printer spool.prn] [--max-files n] [--max-reclen n] [--max-memory n[,m]] [--machine-instruction-limit n] [--mount A=directory] [--drive A] [--shell cmd.exe] [--serial-buffer-size n] [--com1 loopback|port:COMn] [--com2 loopback|port:COMn] [--sound auto|on|off] [--joysticks] or XsBasic --list-codepages or XsBasic --version"}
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
        SessionOptions := BasicSessionOptions{fileCount,recordLength,mounts,defaultDrive,shellService,BasicPeripheralOptions{NULL,NULL,serialBufferSize,serialEndpoints,audioFactory,NULL,joystickFactory},maximumMemory,codePage,machineInstructionLimit}
        IF ProgramPath != NULL .AND. PrinterPath != NULL
            VAR programFile := ProgramPath
            TRY
                programFile := BasicDosFileSystem{SessionOptions,BasicDosErrors{}}:ResolveStartupProgram(ProgramPath):HostPath
            CATCH AS BasicRuntimeException
                // RunFile reports invalid/missing BASIC paths as BASIC errors.
                // Still reject an identical explicitly supplied spool path.
                NOP
            END TRY
            IF String.Equals(Path.GetFullPath(programFile),Path.GetFullPath(PrinterPath),StringComparison.OrdinalIgnoreCase)
                THROW ArgumentException{"The printer spool must be a different file from the BASIC program."}
            ENDIF
        ENDIF
    END CONSTRUCTOR

    PRIVATE STATIC METHOD ParseMemoryLimit(spelling AS STRING) AS INT
        VAR limits := spelling:Split(',')
        IF limits:Length > 2 .OR. (limits[0]:Length == 0 .AND. (limits:Length != 2 .OR. limits[1]:Length == 0))
            THROW ArgumentException{"Use /M:n[,m] with at least one memory limit."}
        ENDIF
        VAR ceiling := BasicSessionOptions.DefaultMemoryLimit
        IF limits[0]:Length != 0
            VAR address := ParseLimit(limits[0])
            IF address <= 0 .OR. address > 65535
                THROW ArgumentException{"The /M address must be between 1 and 65535."}
            ENDIF
            ceiling := Math.Min(ceiling,address)
        ENDIF
        IF limits:Length == 2 .AND. limits[1]:Length != 0
            VAR paragraphs := ParseLimit(limits[1])
            IF paragraphs <= 0 .OR. paragraphs > 65535
                THROW ArgumentException{"The /M paragraph count must be between 1 and 65535."}
            ENDIF
            ceiling := Math.Min(ceiling,paragraphs*16)
        ENDIF
        RETURN ceiling
    END METHOD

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
            THROW ArgumentException{"Invalid numeric startup configuration."}
        END TRY
    END METHOD

    PUBLIC METHOD OpenPrinterStream() AS Stream?
        IF PrinterPath == NULL
            RETURN NULL
        ENDIF
        RETURN FileStream{PrinterPath,FileMode.Append,FileAccess.Write,FileShare.Read}
    END METHOD
END CLASS
