USING System
USING System.Collections.Generic
USING System.Collections.ObjectModel
NAMESPACE XsBasic.Core

// Configuration is immutable. Each BasicRuntime constructs its own device
// state from the configuration supplied by the host or a test.
PUBLIC SEALED CLASS BasicPeripheralOptions
    PUBLIC PROPERTY ClockSource AS TimeProvider AUTO GET
    PUBLIC PROPERTY CharacterDevices AS IReadOnlyDictionary<STRING,Func<IBasicCharacterDevice>> AUTO GET

    PUBLIC CONSTRUCTOR(clockSource := NULL AS TimeProvider?, characterDevices := NULL AS IReadOnlyDictionary<STRING,Func<IBasicCharacterDevice>>?)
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
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicPeripheralServices
    INTERNAL PROPERTY Clock AS BasicClock AUTO GET

    INTERNAL CONSTRUCTOR(options AS BasicPeripheralOptions)
        Clock := BasicClock{options:ClockSource}
    END CONSTRUCTOR
END CLASS
