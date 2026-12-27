USING System
NAMESPACE XsBasic.Core

INTERNAL STATIC CLASS BasicOutputFormatter
    PUBLIC STATIC METHOD Print(parser AS BasicParser, device AS IBasicOutputDevice) AS VOID
        LOCAL trailing := FALSE AS LOGIC
        DO WHILE !parser:AtStatementEnd()
            IF parser:Match("USING")
                BasicUsingFormatter.Print(parser,device)
                RETURN
            ENDIF
            IF parser:Match(";")
                trailing := TRUE
            ELSEIF parser:Match(",")
                VAR nextZone := device:Column+14-device:Column%14
                IF device:Width >= 14 .AND. device:Width != 255 .AND. nextZone >= (device:Width/14)*14
                    device:NewLine()
                ELSE
                    device:WriteText(String{' ',nextZone-device:Column})
                ENDIF
                trailing := TRUE
            ELSEIF parser:PeekKind() == BasicTokenKind.Keyword .AND. (parser:Peek() == "TAB" .OR. parser:Peek() == "SPC")
                PrintSpacing(parser,device)
                trailing := TRUE
            ELSE
                VAR value := parser:Expression(1)
                VAR formatted := value:Format()
                VAR endColumn := device:Column+formatted:Length
                // GIO86 PRINT drops the trailing numeric space at a comma boundary.
                IF value:Kind != '$' .AND. parser:Peek() == "," .AND. endColumn%14 == 0 .AND. (device:Width == 255 .OR. device:Width < 14 .OR. endColumn < (device:Width/14)*14)
                    formatted := formatted:Substring(0,formatted:Length-1)
                ENDIF
                IF device:Width != 255 .AND. device:Column > 0 .AND. device:Column+formatted:Length > device:Width
                    device:NewLine()
                ENDIF
                device:WriteText(formatted)
                parser:ReleaseTemporary(value)
                trailing := FALSE
            ENDIF
        ENDDO
        IF !trailing
            device:NewLine()
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD PrintSpacing(parser AS BasicParser, device AS IBasicOutputDevice) AS VOID
        VAR isTab := parser:Take() == "TAB"
        parser:Require("(")
        VAR value := parser:Expression(1)
        parser:Require(")")
        VAR number := value:AsMbf(IIF(value:Kind == '#',56,24))
        VAR rounded := number:RoundedDecimalMagnitude(0)*number:Mantissa.Sign
        IF rounded < -32768 .OR. rounded > 65535
            THROW BasicRuntimeException{6}
        ENDIF
        // ADRGET admits an unsigned word; TABER treats it as signed.
        VAR count := IIF(rounded > 32767,0,Math.Max(0,(INT)rounded))
        IF isTab
            count := Math.Max(0,count-1)
        ENDIF
        count := IIF(device:Width == 255,count & 255,count%device:Width)
        IF isTab
            IF count < device:Column
                device:NewLine()
            ENDIF
            count -= device:Column
        ENDIF
        device:WriteText(String{' ',count})
    END METHOD

    PUBLIC STATIC METHOD Write(parser AS BasicParser, device AS IBasicOutputDevice) AS VOID
        LOCAL first := TRUE AS LOGIC
        DO WHILE !parser:AtStatementEnd()
            VAR value := parser:Expression(1)
            IF !first
                device:WriteText(",")
            ENDIF
            IF value:Kind == '$'
                device:WriteText(e"\""+value:StringValue()+e"\"")
            ELSE
                device:WriteText(value:NumberText():TrimStart(' '))
            ENDIF
            parser:ReleaseTemporary(value)
            first := FALSE
            IF !parser:Match(",") .AND. !parser:Match(";")
                EXIT
            ENDIF
            IF parser:AtStatementEnd()
                THROW BasicRuntimeException{22}
            ENDIF
        ENDDO
        IF !parser:AtStatementEnd()
            THROW BasicRuntimeException{2}
        ENDIF
        device:NewLine()
    END METHOD
END CLASS
