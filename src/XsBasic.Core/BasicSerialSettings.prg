USING System
USING System.Collections.Generic
USING System.Globalization
NAMESPACE XsBasic.Core

// GIOCOM COMOPN: positional line settings followed by named options.
PUBLIC SEALED CLASS BasicSerialSettings
    PUBLIC PROPERTY BaudRate AS INT AUTO GET PRIVATE SET := 300
    PUBLIC PROPERTY Parity AS CHAR AUTO GET PRIVATE SET := 'E'
    PUBLIC PROPERTY DataBits AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY StopBits AS REAL8 AUTO GET PRIVATE SET := 1
    PUBLIC PROPERTY SuppressRts AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CtsTimeout AS INT AUTO GET PRIVATE SET := 1000
    PUBLIC PROPERTY DsrTimeout AS INT AUTO GET PRIVATE SET := 1000
    PUBLIC PROPERTY CarrierTimeout AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY AppendLineFeed AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY ParityCheck AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY Binary AS LOGIC AUTO GET PRIVATE SET := TRUE
    PUBLIC PROPERTY RawOutput AS LOGIC AUTO GET PRIVATE SET

    PRIVATE CONSTRUCTOR()
    END CONSTRUCTOR

    PUBLIC STATIC METHOD Parse(text AS STRING) AS BasicSerialSettings
        VAR settings := BasicSerialSettings{}
        VAR parts := text:ToUpperInvariant():Split(',')
        LOCAL position := 0 AS INT
        DO WHILE position < Math.Min(4,parts:Length)
            VAR part := parts[position]:Trim()
            IF IsNamedOption(part)
                EXIT
            ENDIF
            IF part:Length > 0
                SWITCH position
                CASE 0
                    settings:BaudRate := ReadNumber(part)
                CASE 1
                    IF part:Length != 1 .OR. !"SMOEN":Contains(part[0])
                        THROW BasicRuntimeException{64}
                    ENDIF
                    settings:Parity := part[0]
                CASE 2
                    settings:DataBits := ReadNumber(part)
                CASE 3
                    settings:StopBits := IIF(part == "1.5",1.5,ReadNumber(part))
                END SWITCH
            ELSEIF position == 3
                settings:StopBits := DefaultStopBits(settings)
            ENDIF
            position++
        ENDDO
        IF position < 4
            settings:StopBits := DefaultStopBits(settings)
        ENDIF
        VAR seen := HashSet<STRING>{StringComparer.Ordinal}
        DO WHILE position < parts:Length
            VAR part := parts[position]:Trim()
            position++
            IF part:Length == 0
                LOOP
            ENDIF
            VAR optionName := IIF(part:Length >= 2,part:Substring(0,2),part)
            IF !seen:Add(optionName)
                THROW BasicRuntimeException{64}
            ENDIF
            SWITCH optionName
            CASE "RS"
                RequireExact(part,"RS")
                settings:SuppressRts := TRUE
            CASE "CS"
                settings:CtsTimeout := ReadTimeout(part)
            CASE "DS"
                settings:DsrTimeout := ReadTimeout(part)
            CASE "CD"
                settings:CarrierTimeout := ReadTimeout(part)
            CASE "LF"
                RequireExact(part,"LF")
                settings:AppendLineFeed := TRUE
            CASE "PE"
                RequireExact(part,"PE")
                settings:ParityCheck := TRUE
            CASE "BI"
                RequireExact(part,"BIN")
                settings:RawOutput := TRUE
            CASE "AS"
                RequireExact(part,"ASC")
                settings:Binary := FALSE
            OTHERWISE
                THROW BasicRuntimeException{64}
            END SWITCH
        ENDDO
        IF settings:SuppressRts .AND. !seen:Contains("CS")
            settings:CtsTimeout := 0
        ENDIF
        VAR byteSize := settings:DataBits+IIF(settings:Parity == 'N',0,1)
        IF Array.IndexOf(<INT>{75,110,150,300,600,1200,1800,2400,4800,9600},settings:BaudRate) < 0 .OR. byteSize < 5 .OR. byteSize > 8 .OR. (settings:StopBits != 1 .AND. settings:StopBits != 1.5 .AND. settings:StopBits != 2) .OR. (!settings:Binary .AND. settings:RawOutput)
            THROW BasicRuntimeException{64}
        ENDIF
        RETURN settings
    END METHOD

    PRIVATE STATIC METHOD DefaultStopBits(settings AS BasicSerialSettings) AS REAL8
        RETURN IIF(settings:BaudRate > 110,1,IIF(settings:DataBits == 5,1.5,2))
    END METHOD

    PRIVATE STATIC METHOD IsNamedOption(part AS STRING) AS LOGIC
        RETURN part:Length >= 2 .AND. (part[0] >= 'A' .AND. part[0] <= 'Z')
    END METHOD

    PRIVATE STATIC METHOD ReadNumber(part AS STRING) AS INT
        IF !Int32.TryParse(part,NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR number) .OR. number > 65535
            THROW BasicRuntimeException{64}
        ENDIF
        RETURN number
    END METHOD

    PRIVATE STATIC METHOD ReadTimeout(part AS STRING) AS INT
        RETURN IIF(part:Length == 2,0,ReadNumber(part:Substring(2)))
    END METHOD

    PRIVATE STATIC METHOD RequireExact(part AS STRING, expected AS STRING) AS VOID
        IF part != expected
            THROW BasicRuntimeException{64}
        ENDIF
    END METHOD
END CLASS
