NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD WriteValues(parser AS BasicParser) AS VOID
        LOCAL first := TRUE AS LOGIC
        DO WHILE !AtEnd(parser)
            VAR value := parser:Expression(1)
            IF !first
                WriteText(",")
            ENDIF
            IF value:Kind == '$'
                WriteText(e"\""+value:StringValue()+e"\"")
            ELSE
                WriteText(value:NumberText():TrimStart(' '))
            ENDIF
            first := FALSE
            IF !parser:Match(",") .AND. !parser:Match(";")
                EXIT
            ENDIF
            IF AtEnd(parser)
                THROW BasicRuntimeException{22}
            ENDIF
        ENDDO
        RequireEnd(parser)
        NewLine()
    END METHOD
END CLASS
