USING System
NAMESPACE XsBasic.Core

// Functional 8253 counter model. Timing is derived from the guest's
// monotonic source, including counter latching and low/high byte sequencing.
INTERNAL SEALED CLASS BasicPitChannel
    INTERNAL CONST ClockFrequency := 1193182 AS INT
    PRIVATE INITONLY _source AS TimeProvider
    PRIVATE _started AS INT64
    PRIVATE _baseCycles AS INT64
    PRIVATE _gate AS LOGIC
    PRIVATE _access := 3 AS INT
    PRIVATE _mode AS INT
    PRIVATE _bcd AS LOGIC
    PRIVATE _lowByte AS BYTE
    PRIVATE _writeHigh AS LOGIC
    PRIVATE _readHigh AS LOGIC
    PRIVATE _latchedCount := -1 AS INT
    INTERNAL PROPERTY Divisor AS INT AUTO GET PRIVATE SET
    INTERNAL PROPERTY Periodic AS LOGIC => _mode == 2 .OR. _mode == 3

    INTERNAL CONSTRUCTOR(source AS TimeProvider, divisor AS INT, mode AS INT, gate AS LOGIC)
        _source := source
        _started := source:GetTimestamp()
        SELF:Divisor := divisor
        _mode := mode
        _gate := gate
    END CONSTRUCTOR

    PRIVATE PROPERTY Cycles AS INT64 => _baseCycles+IIF(_gate,(INT64)Math.Floor(_source:GetElapsedTime(_started,_source:GetTimestamp()):TotalSeconds*ClockFrequency),0)

    INTERNAL METHOD SetGate(enabled AS LOGIC) AS VOID
        IF enabled == _gate
            RETURN
        ENDIF
        _baseCycles := Cycles
        _started := _source:GetTimestamp()
        _gate := enabled
        IF enabled .AND. (Periodic .OR. _mode == 1 .OR. _mode == 5)
            _baseCycles := 0
        ENDIF
    END METHOD

    INTERNAL METHOD Configure(value AS BYTE) AS VOID
        VAR accessMode := (value >> 4) & 3
        IF accessMode == 0
            IF _latchedCount < 0
                _latchedCount := EncodedCounter()
                _readHigh := FALSE
            ENDIF
            RETURN
        ENDIF
        _access := accessMode
        _mode := (value >> 1) & 7
        IF _mode >= 6
            _mode -= 4
        ENDIF
        _bcd := (value & 1) != 0
        _writeHigh := FALSE
        _readHigh := FALSE
        _latchedCount := -1
    END METHOD

    INTERNAL METHOD Write(value AS BYTE) AS LOGIC
        LOCAL encoded AS INT
        SWITCH _access
        CASE 1
            encoded := value
        CASE 2
            encoded := (INT)value << 8
        OTHERWISE
            IF !_writeHigh
                _lowByte := value
                _writeHigh := TRUE
                RETURN FALSE
            ENDIF
            encoded := ((INT)value << 8)|_lowByte
            _writeHigh := FALSE
        END SWITCH
        IF _bcd
            LOCAL count := 0 AS INT
            FOR VAR shift := 12 DOWNTO 0 STEP 4
                count := count*10+Math.Min((encoded >> shift) & 15,9)
            NEXT
            LoadCount(IIF(count == 0,10000,count))
        ELSE
            LoadCount(IIF(encoded == 0,65536,encoded))
        ENDIF
        RETURN TRUE
    END METHOD

    PRIVATE METHOD LoadCount(divisor AS INT) AS VOID
        SELF:Divisor := divisor
        _baseCycles := 0
        _started := _source:GetTimestamp()
    END METHOD

    INTERNAL METHOD ProgramFrequency(frequency AS INT) AS VOID
        Configure(0x36)
        LoadCount(Math.Clamp((INT)Math.Round((REAL8)ClockFrequency/frequency),1,65536))
    END METHOD

    PRIVATE METHOD EncodedCounter() AS INT
        VAR elapsed := Cycles
        VAR phase := (INT)(elapsed%Divisor)
        LOCAL count AS INT
        IF _mode == 3
            // In square-wave mode the counter decrements twice per period
            // and reloads at each change of the output level.
            VAR half := (Divisor+1)/2
            count := IIF(phase < half,Divisor-2*phase,(Divisor & ~1)-2*(phase-half))
        ELSEIF _mode == 2
            count := Divisor-phase
        ELSE
            count := (INT)Math.Max((INT64)0,Divisor-elapsed)
        ENDIF
        IF !_bcd
            RETURN count & 65535
        ENDIF
        LOCAL encoded := 0 AS INT
        FOR VAR shift := 0 UPTO 12 STEP 4
            encoded |= (count%10) << shift
            count /= 10
        NEXT
        RETURN encoded
    END METHOD

    INTERNAL METHOD Read() AS INT
        VAR count := IIF(_latchedCount >= 0,_latchedCount,EncodedCounter())
        LOCAL value AS INT
        IF _access == 2 .OR. (_access == 3 .AND. _readHigh)
            value := (count >> 8) & 255
            _readHigh := FALSE
            _latchedCount := -1
        ELSE
            value := count & 255
            IF _access == 3
                _readHigh := TRUE
            ELSE
                _latchedCount := -1
            ENDIF
        ENDIF
        RETURN value
    END METHOD

    INTERNAL PROPERTY OutputHigh AS LOGIC
        GET
            VAR elapsed := Cycles
            SWITCH _mode
            CASE 2
                RETURN !_gate .OR. elapsed%Divisor != Divisor-1
            CASE 3
                RETURN !_gate .OR. elapsed%Divisor < (Divisor+1)/2
            CASE 4
            CASE 5
                RETURN elapsed != Divisor
            OTHERWISE
                RETURN elapsed >= Divisor
            END SWITCH
        END GET
    END PROPERTY
END CLASS

// The PC speaker has a timer gate and a data-enable bit in port 61h.
// High-level BASIC notes and raw register programming share the sound engine.
INTERNAL SEALED CLASS BasicTimerPorts
    PRIVATE INITONLY _channels AS BasicPitChannel[]
    PRIVATE INITONLY _sound AS BasicSoundEngine
    PRIVATE _speakerControl AS BYTE

    INTERNAL CONSTRUCTOR(source AS TimeProvider, sound AS BasicSoundEngine)
        _sound := sound
        _channels := <BasicPitChannel>{BasicPitChannel{source,65536,3,TRUE},BasicPitChannel{source,18,2,TRUE},BasicPitChannel{source,65536,3,FALSE}}
        _sound:ToneChanged := { tone => ApplyBasicTone(tone) }
    END CONSTRUCTOR

    PRIVATE METHOD ApplyBasicTone(tone AS BasicSpeakerTone?) AS VOID
        VAR audible := tone != NULL .AND. tone:Frequency > 0
        _speakerControl := (BYTE)((_speakerControl & ~3) | IIF(audible,3,0))
        IF audible
            _channels[2]:ProgramFrequency(tone:Frequency)
        ENDIF
        _channels[2]:SetGate(audible)
    END METHOD

    PRIVATE METHOD UpdatePortTone() AS VOID
        VAR speaker := _channels[2]
        VAR enabled := (_speakerControl & 3) == 3 .AND. speaker:Periodic
        _sound:ApplyPortTone(BasicPitChannel.ClockFrequency/speaker:Divisor,enabled)
    END METHOD

    INTERNAL METHOD Read(port AS INT) AS INT
        _sound:Advance()
        SWITCH port
        CASE 0x61
            RETURN (_speakerControl & ~32) | IIF(_channels[2]:OutputHigh,32,0)
        CASE 0x62
            RETURN IIF(_channels[2]:OutputHigh,32,0)
        CASE 0x43
            RETURN 0
        END SWITCH
        RETURN _channels[port-0x40]:Read()
    END METHOD

    INTERNAL METHOD Write(port AS INT, value AS BYTE) AS VOID
        _sound:Advance()
        SWITCH port
        CASE 0x43
            VAR channel := (value >> 6) & 3
            IF channel < _channels:Length
                _channels[channel]:Configure(value)
            ENDIF
        CASE 0x61
            VAR changed := ((_speakerControl ~ value) & 3) != 0
            _speakerControl := value
            _channels[2]:SetGate((value & 1) != 0)
            IF changed
                UpdatePortTone()
            ENDIF
        CASE 0x62
            RETURN
        OTHERWISE
            VAR loaded := _channels[port-0x40]:Write(value)
            IF loaded .AND. port == 0x42 .AND. (_speakerControl & 3) == 3
                UpdatePortTone()
            ENDIF
        END SWITCH
    END METHOD
END CLASS
