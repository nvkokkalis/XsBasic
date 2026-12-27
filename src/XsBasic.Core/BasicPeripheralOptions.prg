USING System
USING System.Collections.Generic
USING System.Collections.ObjectModel
NAMESPACE XsBasic.Core

// Configuration is immutable. Each BasicRuntime constructs its own device
// state from the configuration supplied by the host or a test.
PUBLIC SEALED CLASS BasicPeripheralOptions
    PUBLIC PROPERTY ClockSource AS TimeProvider AUTO GET
    PUBLIC PROPERTY CharacterDevices AS IReadOnlyDictionary<STRING,Func<IBasicCharacterDevice>> AUTO GET
    PUBLIC PROPERTY SerialBufferSize AS INT AUTO GET
    PUBLIC PROPERTY SerialEndpoints AS IReadOnlyDictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>> AUTO GET
    PUBLIC PROPERTY AudioFactory AS Func<IBasicAudioSink>? AUTO GET

    PUBLIC CONSTRUCTOR(clockSource := NULL AS TimeProvider?, characterDevices := NULL AS IReadOnlyDictionary<STRING,Func<IBasicCharacterDevice>>?, serialBufferSize := 256 AS INT, serialEndpoints := NULL AS IReadOnlyDictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>?, audioFactory := NULL AS Func<IBasicAudioSink>?)
        SELF:ClockSource := clockSource ?? TimeProvider.System
        VAR devices := Dictionary<STRING,Func<IBasicCharacterDevice>>{StringComparer.OrdinalIgnoreCase}
        IF characterDevices != NULL
            FOREACH entry AS KeyValuePair<STRING,Func<IBasicCharacterDevice>> IN characterDevices
                VAR name := BasicDosFileSystem.DosName(entry:Key)
                IF name == NULL .OR. name:Contains('.') .OR. !String.Equals(entry:Key,name,StringComparison.OrdinalIgnoreCase) .OR. !devices:TryAdd(name,entry:Value)
                    THROW ArgumentException{"Register each DOS character device once, using an 8-character device name."}
                ENDIF
            NEXT
        ENDIF
        SELF:CharacterDevices := ReadOnlyDictionary<STRING,Func<IBasicCharacterDevice>>{devices}
        IF serialBufferSize < 0 .OR. serialBufferSize > 65535
            THROW ArgumentException{"Serial receive buffer size must be between 0 and 65535."}
        ENDIF
        SELF:SerialBufferSize := serialBufferSize
        VAR endpoints := Dictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{}
        IF serialEndpoints != NULL
            FOREACH entry AS KeyValuePair<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>> IN serialEndpoints
                IF entry:Key < 1 .OR. entry:Key > 2
                    THROW ArgumentException{"Configure serial endpoints for COM1 or COM2."}
                ENDIF
                endpoints:Add(entry:Key,entry:Value)
            NEXT
        ENDIF
        SELF:SerialEndpoints := ReadOnlyDictionary<INT,Func<BasicSerialSettings,INT,IBasicSerialEndpoint>>{endpoints}
        SELF:AudioFactory := audioFactory
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicPeripheralServices IMPLEMENTS IDisposable
    INTERNAL PROPERTY Clock AS BasicClock AUTO GET
    INTERNAL PROPERTY Serial AS BasicSerialPorts AUTO GET
    INTERNAL PROPERTY Sound AS BasicSoundEngine AUTO GET
    INTERNAL PROPERTY Music AS BasicMusicPlayer AUTO GET

    INTERNAL CONSTRUCTOR(options AS BasicPeripheralOptions, errors AS BasicDosErrors)
        Clock := BasicClock{options:ClockSource}
        Serial := BasicSerialPorts{options,errors}
        Sound := BasicSoundEngine{options:ClockSource,options:AudioFactory?:Invoke()}
        Music := BasicMusicPlayer{Sound}
    END CONSTRUCTOR

    PUBLIC METHOD Dispose() AS VOID
        Sound:Dispose()
    END METHOD
END CLASS
