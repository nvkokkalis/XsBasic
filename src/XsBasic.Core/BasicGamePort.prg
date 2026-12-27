USING System
NAMESPACE XsBasic.Core

// IBM Personal Computer Technical Reference, Game Control Adapter.
// OUT 201h starts four resistive-input pulses. The active-low buttons
// remain readable independently of the pulse conversion.
INTERNAL SEALED CLASS BasicGamePort
    INTERNAL CONST Address := 0x201 AS INT
    PRIVATE INITONLY _source AS TimeProvider
    PRIVATE INITONLY _peripherals AS BasicPeripheralServices
    PRIVATE INITONLY _axes := INT[]{4} AS INT[]
    PRIVATE INITONLY _duration := INT64[]{4} AS INT64[]
    PRIVATE _started AS INT64
    PRIVATE _charged AS LOGIC

    INTERNAL CONSTRUCTOR(source AS TimeProvider, peripherals AS BasicPeripheralServices)
        _source := source
        _peripherals := peripherals
    END CONSTRUCTOR

    INTERNAL METHOD Trigger() AS VOID
        _peripherals:PollInput()
        _peripherals:Input:CopyAxes(_axes)
        FOR VAR index := 0 UPTO _axes:Length-1
            // Map the calibrated BASIC axis to the nominal 0–100 kOhm
            // range. The documented pulse is 24.2 us + 0.011 us/Ohm.
            _duration[index] := 242+(INT64)11000*_axes[index]/255
        NEXT
        _started := _source:GetTimestamp()
        _charged := TRUE
    END METHOD

    INTERNAL METHOD Read() AS INT
        _peripherals:PollInput()
        VAR value := _peripherals:Input:GamePortButtons()
        IF _charged
            VAR elapsed := _source:GetElapsedTime(_started,_source:GetTimestamp()):Ticks
            FOR VAR index := 0 UPTO _duration:Length-1
                IF elapsed < _duration[index]
                    value |= 1 << index
                ENDIF
            NEXT
            _charged := (value & 15) != 0
        ENDIF
        RETURN value
    END METHOD
END CLASS
