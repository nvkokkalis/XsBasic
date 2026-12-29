USING System
USING System.Globalization
USING System.Numerics
NAMESPACE XsBasic.Core

// DATE$ and TIME$ set the guest clock. The elapsed clock remains monotonic
// for device timing and is independent of changes to the guest date/time.
INTERNAL SEALED CLASS BasicClock
    PRIVATE CONST BiosTicksPerDay := 0x1800B0 AS INT64
    PRIVATE INITONLY _source AS TimeProvider
    PRIVATE _baseTime AS DateTime
    PRIVATE _baseTimestamp AS INT64
    PRIVATE _biosDate AS DateTime
    PRIVATE _midnightFlag AS BYTE

    INTERNAL CONSTRUCTOR(source AS TimeProvider)
        _source := source
        _baseTime := source:GetLocalNow():DateTime
        _baseTimestamp := source:GetTimestamp()
        _biosDate := _baseTime.Date
    END CONSTRUCTOR

    INTERNAL PROPERTY Now AS DateTime => _baseTime.Add(_source:GetElapsedTime(_baseTimestamp,_source:GetTimestamp()))
    INTERNAL PROPERTY DateText AS STRING => Now.ToString("MM-dd-yyyy",CultureInfo.InvariantCulture)
    INTERNAL PROPERTY TimeText AS STRING => Now.ToString("HH:mm:ss",CultureInfo.InvariantCulture)

    PRIVATE METHOD ObserveDate(value AS DateTime) AS VOID
        IF value.Date > _biosDate
            _midnightFlag := 1
        ENDIF
        _biosDate := value.Date
    END METHOD

    PRIVATE METHOD BiosTicks() AS INT64
        VAR value := Now
        ObserveDate(value)
        RETURN value.TimeOfDay.Ticks*BiosTicksPerDay/TimeSpan.TicksPerDay
    END METHOD

    INTERNAL METHOD ReadBiosTicks(midnight OUT BYTE) AS INT64
        VAR count := BiosTicks()
        midnight := _midnightFlag
        _midnightFlag := 0
        RETURN count
    END METHOD

    INTERNAL METHOD SetBiosTicks(count AS INT64) AS VOID
        IF count < 0 .OR. count >= BiosTicksPerDay
            THROW BasicRuntimeException{5}
        ENDIF
        UpdateBiosTicks(count)
        _midnightFlag := 0
    END METHOD

    PRIVATE METHOD UpdateBiosTicks(count AS INT64) AS VOID
        VAR ticks := (count*TimeSpan.TicksPerDay+BiosTicksPerDay-1)/BiosTicksPerDay
        SetClock(Now.Date.AddTicks(ticks))
    END METHOD

    INTERNAL METHOD TryReadBiosByte(address AS INT, value OUT BYTE) AS LOGIC
        value := 0
        IF address >= 0x46C .AND. address <= 0x46F
            VAR shift := (address-0x46C)*8
            value := (BYTE)((BiosTicks() >> shift) & 255)
        ELSEIF address == 0x470
            ObserveDate(Now)
            value := _midnightFlag
        ELSE
            RETURN FALSE
        ENDIF
        RETURN TRUE
    END METHOD

    INTERNAL METHOD TryWriteBiosByte(address AS INT, value AS BYTE) AS LOGIC
        IF address >= 0x46C .AND. address <= 0x46F
            VAR shift := (address-0x46C)*8
            VAR mask := (INT64)255 << shift
            VAR count := (BiosTicks() & ~mask) | ((INT64)value << shift)
            IF count < BiosTicksPerDay
                UpdateBiosTicks(count)
            ENDIF
        ELSEIF address == 0x470
            ObserveDate(Now)
            _midnightFlag := value
        ELSE
            RETURN FALSE
        ENDIF
        RETURN TRUE
    END METHOD

    INTERNAL METHOD TimerValue() AS BasicValue
        // The DOS reference reports the single-precision timer in 1/20 s
        // increments. Keep the fractional result in the shared MBF codec.
        LOCAL ticks AS INT64
        ticks := Now.TimeOfDay.Ticks/(TimeSpan.TicksPerSecond/20)
        RETURN BasicValue{BasicMbf.FromRational(BigInteger{ticks},BigInteger{20},0,24)}
    END METHOD

    INTERNAL METHOD SetDate(text AS STRING) AS VOID
        VAR parts := text:Split(<CHAR>{'-','/'})
        IF parts:Length != 3
            THROW BasicRuntimeException{5}
        ENDIF
        VAR month := Digits(parts[0],2)
        VAR day := Digits(parts[1],2)
        VAR year := Digits(parts[2],4)
        IF parts[2]:Length <= 2
            IF year <= 77
                year += 2000
            ELSEIF year >= 80
                year += 1900
            ENDIF
        ELSEIF parts[2]:Length != 4
            THROW BasicRuntimeException{5}
        ENDIF
        IF year < 1980 .OR. year > 2099 .OR. month < 1 .OR. month > 12 .OR. day < 1 .OR. day > DateTime.DaysInMonth(year,month)
            THROW BasicRuntimeException{5}
        ENDIF
        SetClock(DateTime{year,month,day}:Add(Now.TimeOfDay))
    END METHOD

    INTERNAL METHOD SetTime(text AS STRING) AS VOID
        VAR parts := text:Split(<CHAR>{':','.'})
        IF parts:Length > 4
            THROW BasicRuntimeException{5}
        ENDIF
        VAR hour := Digits(parts[0],2)
        VAR minute := IIF(parts:Length >= 2,Digits(parts[1],2),0)
        VAR second := IIF(parts:Length >= 3,Digits(parts[2],2),0)
        VAR hundredths := IIF(parts:Length == 4,Digits(parts[3],2),0)
        IF hour >= 24 .OR. minute >= 60 .OR. second >= 60
            THROW BasicRuntimeException{5}
        ENDIF
        SetClock(Now.Date.Add(TimeSpan{0,hour,minute,second,hundredths*10}))
    END METHOD

    PRIVATE METHOD SetClock(value AS DateTime) AS VOID
        ObserveDate(Now)
        _baseTime := value
        _baseTimestamp := _source:GetTimestamp()
        _biosDate := value.Date
    END METHOD

    PRIVATE STATIC METHOD Digits(text AS STRING, maximumLength AS INT) AS INT
        IF text:Length == 0 .OR. text:Length > maximumLength .OR. !Int32.TryParse(text,NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR number)
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN number
    END METHOD
END CLASS
