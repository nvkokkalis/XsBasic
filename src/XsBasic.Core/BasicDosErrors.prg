USING System
USING System.IO
NAMESPACE XsBasic.Core

// Keep DOS extended results independently of the interpreter's ERR/ERL.
INTERNAL SEALED CLASS BasicDosErrors
    PRIVATE _extended AS INT
    PRIVATE _errorClass AS INT
    PRIVATE _action AS INT
    PRIVATE _locus AS INT
    PRIVATE _deviceCode AS INT
    PRIVATE _deviceName := "" AS STRING
    PRIVATE _contextName := "" AS STRING
    PRIVATE _contextCharacter AS LOGIC

    INTERNAL PROPERTY DeviceError AS INT => BasicValueBytes.SignedWord(_deviceCode)
    INTERNAL PROPERTY DeviceName AS STRING => _deviceName

    INTERNAL METHOD BeginDisk(letter AS CHAR) AS VOID
        _contextCharacter := FALSE
        _contextName := letter:ToString()+":"
    END METHOD

    INTERNAL METHOD Begin(spec AS BasicFileSpec) AS VOID
        IF spec:Device == BasicFileDevice.Disk
            VAR letter := spec:Drive
            IF letter == ' '
                VAR root := Path.GetPathRoot(Path.GetFullPath(spec:HostPath)) ?? ""
                letter := IIF(root:Length >= 2 .AND. root[1] == ':',Char.ToUpperInvariant(root[0]),'C')
            ENDIF
            BeginDisk(letter)
            RETURN
        ENDIF
        _contextCharacter := TRUE
        SWITCH spec:Device
        CASE BasicFileDevice.Keyboard
            _contextName := "KYBD:"
        CASE BasicFileDevice.Screen
            _contextName := "SCRN:"
        CASE BasicFileDevice.ConsoleOutput
            _contextName := "CONS:"
        CASE BasicFileDevice.Printer1
            _contextName := "LPT1:"
        CASE BasicFileDevice.Printer2
            _contextName := "LPT2:"
        CASE BasicFileDevice.Printer3
            _contextName := "LPT3:"
        CASE BasicFileDevice.CustomDevice
            _contextName := spec:HostPath
        CASE BasicFileDevice.Serial1
            _contextName := "COM1:"
        CASE BasicFileDevice.Serial2
            _contextName := "COM2:"
        OTHERWISE
            _contextName := "NUL"
        END SWITCH
    END METHOD

    INTERNAL METHOD Record(code AS INT, extended AS INT, errorClass AS INT, action AS INT, locus := 2 AS INT) AS BasicRuntimeException
        _extended := extended
        _errorClass := errorClass
        _action := action
        _locus := locus
        RETURN BasicRuntimeException{code}
    END METHOD

    INTERNAL METHOD Clear() AS VOID
        _extended := 0
        _errorClass := 0
        _action := 0
        _locus := 0
    END METHOD

    INTERNAL METHOD SerialFailure(number AS INT, failure AS BasicRuntimeException) AS BasicRuntimeException
        SELF:Begin(BasicFileSpec{(BasicFileDevice)((INT)BasicFileDevice.Serial1+number-1)})
        SWITCH failure:Code
        CASE 24
            RETURN Record(24,121,5,4,4)
        CASE 25
            RETURN Record(25,21,5,7,4)
        CASE 57
            RETURN Record(57,31,11,4,4)
        CASE 68
            RETURN Critical(68,20,5,4)
        CASE 69
            RETURN Record(69,111,1,4,4)
        CASE 70
            RETURN Record(70,5,3,4,4)
        END SWITCH
        RETURN failure
    END METHOD

    // DOS INT 24h critical codes are the low byte of ERDEV. The high byte
    // contains the modeled device attributes, and ERDEV$ carries its name.
    INTERNAL METHOD Critical(code AS INT, extended AS INT, errorClass AS INT, action AS INT) AS BasicRuntimeException
        _deviceCode := (extended-19) | IIF(_contextCharacter,0x8000,0)
        _deviceName := IIF(_contextCharacter,_contextName:PadRight(8),_contextName)
        RETURN Record(code,extended,errorClass,action,IIF(_contextCharacter,4,2))
    END METHOD

    INTERNAL METHOD Extended(selector AS INT) AS INT
        SWITCH selector
        CASE 0
            RETURN _extended
        CASE 1
            RETURN _errorClass
        CASE 2
            RETURN _action
        CASE 3
            RETURN _locus
        END SWITCH
        THROW BasicRuntimeException{5}
    END METHOD

    INTERNAL METHOD Translate(ex AS Exception) AS BasicRuntimeException
        IF ex IS FileNotFoundException
            RETURN Record(53,2,8,4)
        ELSEIF ex IS DirectoryNotFoundException
            RETURN Record(76,3,8,4)
        ELSEIF ex IS UnauthorizedAccessException
            RETURN Record(70,5,3,4)
        ELSEIF ex IS ArgumentException .OR. ex IS NotSupportedException
            RETURN Record(64,123,7,4)
        ENDIF
        VAR hostCode := ex:HResult & 0xFFFF
        SWITCH hostCode
        CASE 2
            RETURN Record(53,2,8,4)
        CASE 3
            RETURN Record(76,3,8,4)
        CASE 5
            RETURN Record(70,5,3,4)
        CASE 19
            RETURN Critical(70,19,3,7)
        CASE 20
            RETURN Critical(68,20,5,4)
        CASE 21
            RETURN Critical(71,21,5,7)
        CASE 22
        CASE 24
            RETURN Critical(57,hostCode,7,4)
        CASE 23
        CASE 26
        CASE 27
            RETURN Critical(72,hostCode,11,7)
        CASE 25
        CASE 29
        CASE 30
            RETURN Critical(57,hostCode,5,1)
        CASE 28
            RETURN Critical(27,28,1,7)
        CASE 31
            RETURN Critical(57,31,13,4)
        CASE 32
        CASE 33
            RETURN Record(70,hostCode,10,2)
        CASE 39
        CASE 112
            RETURN Record(61,112,1,4)
        CASE 80
        CASE 183
            RETURN Record(58,80,12,4)
        CASE 123
        CASE 206
            RETURN Record(64,123,7,4)
        CASE 145
            RETURN Record(75,5,3,4)
        END SWITCH
        RETURN Record(57,31,11,4)
    END METHOD
END CLASS
