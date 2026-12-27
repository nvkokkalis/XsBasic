USING System
NAMESPACE XsBasic.Core

// Configuration is immutable. Each BasicRuntime constructs its own device
// state from the configuration supplied by the host or a test.
PUBLIC SEALED CLASS BasicPeripheralOptions
    PUBLIC PROPERTY ClockSource AS TimeProvider AUTO GET

    PUBLIC CONSTRUCTOR(clockSource := NULL AS TimeProvider?)
        SELF:ClockSource := clockSource ?? TimeProvider.System
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicPeripheralServices
    INTERNAL PROPERTY Clock AS BasicClock AUTO GET

    INTERNAL CONSTRUCTOR(options AS BasicPeripheralOptions)
        Clock := BasicClock{options:ClockSource}
    END CONSTRUCTOR
END CLASS
