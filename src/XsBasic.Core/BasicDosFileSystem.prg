USING System
USING System.Collections.Generic
USING System.IO
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicFileMode
    @@Input := 1
    Output := 2
    Random := 4
    Append := 8
END ENUM

INTERNAL ENUM BasicFileDevice
    Disk
    Keyboard
    Screen
    ConsoleOutput
    Printer1
    Printer2
    Printer3
    NullDevice
    CustomDevice
    Serial1
    Serial2
END ENUM

INTERNAL SEALED CLASS BasicFileSpec
    INTERNAL PROPERTY Device AS BasicFileDevice AUTO GET
    INTERNAL PROPERTY HostPath AS STRING AUTO GET
    INTERNAL PROPERTY Drive AS CHAR AUTO GET
    INTERNAL PROPERTY DeviceOptions AS STRING AUTO GET

    INTERNAL CONSTRUCTOR(device AS BasicFileDevice, hostPath := "" AS STRING, drive := ' ' AS CHAR, deviceOptions := "" AS STRING)
        SELF:Device := device
        SELF:HostPath := hostPath
        SELF:Drive := drive
        SELF:DeviceOptions := deviceOptions
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicDosDrive
    INTERNAL PROPERTY Root AS STRING AUTO GET
    INTERNAL PROPERTY Current AS STRING AUTO GET SET
    INTERNAL PROPERTY Mounted AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(root AS STRING, current AS STRING, mounted AS LOGIC)
        SELF:Root := root
        SELF:Current := current
        SELF:Mounted := mounted
    END CONSTRUCTOR
END CLASS

// Current directories and mounted roots belong to the BASIC session. The
// host process's current directory is only read at construction time.
INTERNAL SEALED PARTIAL CLASS BasicDosFileSystem
    PRIVATE INITONLY _drives := Dictionary<CHAR,BasicDosDrive>{} AS Dictionary<CHAR,BasicDosDrive>
    PRIVATE _defaultDrive AS CHAR
    PRIVATE INITONLY _errors AS BasicDosErrors
    PRIVATE INITONLY _options AS BasicPeripheralOptions
    PRIVATE INITONLY _codePage AS BasicCodePage

    INTERNAL CONSTRUCTOR(options AS BasicSessionOptions, errors AS BasicDosErrors)
        _errors := errors
        _options := options:Peripherals
        _codePage := options:CodePage
        VAR current := BasicWindowsFileNames.Canonical(Directory.GetCurrentDirectory())
        VAR root := Path.GetPathRoot(current) ?? current
        VAR nativeDrive := IIF(root:Length >= 2 .AND. root[1] == ':',Char.ToUpperInvariant(root[0]),'C')
        _drives:Add(nativeDrive,BasicDosDrive{root,current,FALSE})
        FOREACH entry AS KeyValuePair<CHAR,STRING> IN options:Mounts
            VAR mounted := BasicWindowsFileNames.Canonical(entry:Value)
            _drives[entry:Key] := BasicDosDrive{mounted,mounted,TRUE}
        NEXT
        _defaultDrive := IIF(options:DefaultDrive == ' ',nativeDrive,options:DefaultDrive)
        IF options:DefaultDrive != ' '
            TRY
                GetDrive(_defaultDrive)
            CATCH AS BasicRuntimeException
                THROW ArgumentException{"The default DOS drive is unavailable."}
            END TRY
        ENDIF
    END CONSTRUCTOR

    INTERNAL PROPERTY CurrentDirectory AS STRING => GetDrive(_defaultDrive):Current
    INTERNAL PROPERTY DefaultDrive AS CHAR => _defaultDrive

    INTERNAL METHOD SelectDrive(driveNumber AS INT) AS INT
        IF driveNumber >= 0 .AND. driveNumber < 26
            VAR letter := (CHAR)((INT)'A'+driveNumber)
            TRY
                GetDrive(letter)
                _defaultDrive := letter
            CATCH AS BasicRuntimeException
                // DOS function 0Eh leaves an unavailable default drive
                // unchanged and still returns the logical drive count.
                _errors:Clear()
            END TRY
        ENDIF
        LOCAL count := 3 AS INT
        FOREACH letter AS CHAR IN _drives:Keys
            count := Math.Max(count,(INT)letter-(INT)'A'+1)
        NEXT
        RETURN count
    END METHOD

    PRIVATE METHOD GetDrive(letter AS CHAR) AS BasicDosDrive
        IF _drives:TryGetValue(letter,OUT VAR mapped)
            RETURN mapped
        ENDIF
        VAR root := letter:ToString()+":\"
        IF !OperatingSystem.IsWindows() .OR. !Directory.Exists(root)
            _errors:BeginDisk(letter)
            THROW _errors:Critical(71,21,5,7)
        ENDIF
        mapped := BasicDosDrive{root,root,FALSE}
        _drives:Add(letter,mapped)
        RETURN mapped
    END METHOD

    INTERNAL METHOD Resolve(text AS STRING, mode AS BasicFileMode, programExtension := FALSE AS LOGIC) AS BasicFileSpec
        text := text:Trim(' ')
        IF text:Length == 0
            THROW BasicRuntimeException{52}
        ENDIF
        VAR explicitDevice := text:StartsWith("\DEV\",StringComparison.OrdinalIgnoreCase)
        VAR registeredName := IIF(explicitDevice,text:Substring(5),text:TrimEnd(':'))
        IF (explicitDevice .OR. text:EndsWith(':')) .AND. _options:CharacterDevices:ContainsKey(registeredName)
            RETURN BasicFileSpec{BasicFileDevice.CustomDevice,registeredName:ToUpperInvariant()}
        ENDIF
        VAR device := DeviceName(text,mode)
        IF device != BasicFileDevice.Disk
            VAR deviceOptions := ""
            IF device >= BasicFileDevice.Printer1 .AND. device <= BasicFileDevice.Printer3 .AND. text:StartsWith("LPT",StringComparison.OrdinalIgnoreCase) .AND. text:Length >= 5 .AND. text[4] == ':'
                deviceOptions := text:Substring(5):ToUpperInvariant()
                IF deviceOptions != "" .AND. deviceOptions != "BIN"
                    THROW BasicRuntimeException{64}
                ENDIF
            ELSEIF device == BasicFileDevice.Serial1 .OR. device == BasicFileDevice.Serial2
                IF text:StartsWith("COM",StringComparison.OrdinalIgnoreCase) .AND. text:Length >= 5 .AND. text[4] == ':'
                    deviceOptions := text:Substring(5)
                ENDIF
            ENDIF
            RETURN BasicFileSpec{device,"",' ',deviceOptions}
        ENDIF
        IF text:EndsWith(':')
            THROW BasicRuntimeException{52}
        ENDIF
        RETURN ResolvePath(text,programExtension,FALSE)
    END METHOD

    PRIVATE STATIC METHOD DeviceName(text AS STRING, mode AS BasicFileMode) AS BasicFileDevice
        VAR name := text:ToUpperInvariant()
        SWITCH name
        CASE "SCRN:"
            RETURN BasicFileDevice.Screen
        CASE "KYBD:"
            RETURN BasicFileDevice.Keyboard
        CASE "CONS:"
            RETURN BasicFileDevice.ConsoleOutput
        CASE "LPT1:"
            RETURN BasicFileDevice.Printer1
        CASE "LPT2:"
            RETURN BasicFileDevice.Printer2
        CASE "LPT3:"
            RETURN BasicFileDevice.Printer3
        END SWITCH
        IF name:Length >= 5 .AND. name:StartsWith("LPT") .AND. name[3] >= '1' .AND. name[3] <= '3' .AND. name[4] == ':'
            RETURN (BasicFileDevice)((INT)BasicFileDevice.Printer1+name[3]-'1')
        ENDIF
        IF name:StartsWith("COM1:")
            RETURN BasicFileDevice.Serial1
        ELSEIF name:StartsWith("COM2:")
            RETURN BasicFileDevice.Serial2
        ELSEIF name:StartsWith("CAS1:")
            THROW BasicRuntimeException{68}
        ENDIF
        // DOS reserved filenames also work with a drive or directory prefix.
        VAR last := Math.Max(name:LastIndexOf((CHAR)92),name:LastIndexOf('/'))
        last := Math.Max(last,name:LastIndexOf(':'))
        VAR basename := IIF(last == name:Length-1,name:TrimEnd(':'),name:Substring(last+1))
        VAR dot := basename:IndexOf('.')
        IF dot >= 0
            basename := basename:Substring(0,dot)
        ENDIF
        SWITCH basename
        CASE "CON"
            RETURN IIF(mode == BasicFileMode.@@Input,BasicFileDevice.Keyboard,BasicFileDevice.Screen)
        CASE "PRN"
        CASE "LPT1"
            RETURN BasicFileDevice.Printer1
        CASE "LPT2"
            RETURN BasicFileDevice.Printer2
        CASE "LPT3"
            RETURN BasicFileDevice.Printer3
        CASE "NUL"
            RETURN BasicFileDevice.NullDevice
        CASE "AUX"
        CASE "COM1"
            RETURN BasicFileDevice.Serial1
        CASE "COM2"
            RETURN BasicFileDevice.Serial2
        END SWITCH
        RETURN BasicFileDevice.Disk
    END METHOD

    INTERNAL METHOD ResolveStartupProgram(filename AS STRING) AS BasicFileSpec
        // Existing native paths remain available to both executable hosts.
        // Otherwise use the same DOS drive and default-extension resolution
        // as LOAD/RUN inside the interpreter.
        IF File.Exists(filename)
            RETURN BasicFileSpec{BasicFileDevice.Disk,Path.GetFullPath(filename)}
        ENDIF
        RETURN ResolvePath(filename,TRUE,FALSE)
    END METHOD

    INTERNAL METHOD ResolvePath(text AS STRING, programExtension AS LOGIC, isDirectory AS LOGIC) AS BasicFileSpec
        text := text:Trim(' ')
        IF String.IsNullOrEmpty(text)
            THROW BasicRuntimeException{64}
        ENDIF
        TRY
            // Preserve explicit native UNC paths as well as native drive paths.
            IF text:StartsWith(e"\\\\",StringComparison.Ordinal)
                VAR nativePath := IIF(isDirectory,text,WithExtension(text,programExtension))
                RETURN BasicFileSpec{BasicFileDevice.Disk,BasicWindowsFileNames.Canonical(nativePath),_defaultDrive}
            ENDIF
            VAR letter := _defaultDrive
            VAR explicitDrive := text:Length >= 2 .AND. text[1] == ':'
            IF explicitDrive
                letter := Char.ToUpperInvariant(text[0])
                IF letter < 'A' .OR. letter > 'Z'
                    THROW BasicRuntimeException{52}
                ENDIF
                text := text:Substring(2)
            ENDIF
            IF text:Contains(':')
                THROW BasicRuntimeException{64}
            ENDIF
            IF !isDirectory .AND. (text:Length == 0 .OR. text:EndsWith((CHAR)92) .OR. text:EndsWith('/'))
                THROW BasicRuntimeException{64}
            ENDIF
            VAR drive := GetDrive(letter)
            _errors:BeginDisk(letter)
            VAR rooted := text:StartsWith((CHAR)92) .OR. text:StartsWith('/')
            VAR nativeAbsolute := rooted .AND. !drive:Mounted .AND. (explicitDrive .OR. !OperatingSystem.IsWindows())
            VAR current := IIF(rooted,drive:Root,drive:Current)
            VAR parts := text:Split(<CHAR>{(CHAR)92,'/'},StringSplitOptions.RemoveEmptyEntries)
            FOR VAR index := 0 UPTO parts:Length-1
                VAR component := parts[index]
                IF index == parts:Length-1 .AND. !isDirectory .AND. (component == "." .OR. component == "..")
                    THROW BasicRuntimeException{64}
                ENDIF
                IF component == "."
                    LOOP
                ELSEIF component == ".."
                    IF !SamePath(current,drive:Root)
                        current := Path.GetDirectoryName(current) ?? drive:Root
                    ENDIF
                    LOOP
                ENDIF
                IF index == parts:Length-1 .AND. !isDirectory
                    component := WithExtension(component,programExtension)
                ENDIF
                IF component:Length == 0 .OR. component:IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 .OR. component:Contains('*') .OR. component:Contains('?')
                    THROW BasicRuntimeException{64}
                ENDIF
                VAR exact := Path.Combine(current,component)
                IF Directory.Exists(exact) .OR. File.Exists(exact)
                    current := exact
                    LOOP
                ENDIF
                VAR shortName := BasicDosName.Normalize(component,_codePage)
                IF shortName != NULL
                    VAR alternate := Path.Combine(current,shortName)
                    IF Directory.Exists(alternate) .OR. File.Exists(alternate) .OR. !nativeAbsolute
                        current := alternate
                        LOOP
                    ENDIF
                ELSEIF !nativeAbsolute
                    THROW BasicRuntimeException{64}
                ENDIF
                current := exact
            NEXT
            RETURN BasicFileSpec{BasicFileDevice.Disk,BasicWindowsFileNames.Canonical(current),letter}
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    INTERNAL STATIC METHOD SamePath(left AS STRING, right AS STRING) AS LOGIC
        RETURN String.Equals(Path.TrimEndingDirectorySeparator(left),Path.TrimEndingDirectorySeparator(right),StringComparison.OrdinalIgnoreCase)
    END METHOD

    PRIVATE STATIC METHOD WithExtension(name AS STRING, programExtension AS LOGIC) AS STRING
        IF name == "." .OR. name == ".."
            THROW BasicRuntimeException{64}
        ENDIF
        IF name:EndsWith('.')
            RETURN name:Substring(0,name:Length-1)
        ENDIF
        RETURN IIF(programExtension .AND. !Path.GetFileName(name):Contains('.'),name+".BAS",name)
    END METHOD

END CLASS
