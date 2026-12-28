USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// DSKCOM INPDOR uses per-destination terminators, one backed-up byte and
// separate line-input handling. A file never restarts a console input prompt.
INTERNAL STATIC CLASS BasicFileFieldReader
    INTERNAL STATIC METHOD Read(dataFile AS BasicDataFile, kind AS CHAR, wholeLine AS LOGIC, context AS BasicNumericContext, cancellation AS CancellationToken) AS BasicValue
        VAR character := dataFile:ReadByte(cancellation,FALSE)
        IF character < 0
            THROW BasicRuntimeException{62}
        ENDIF
        VAR bytes := List<BYTE>{}
        IF wholeLine
            DO WHILE character >= 0 .AND. character != 13
                IF character != 0
                    bytes:Add((BYTE)character)
                    // DSKCOM STRCHR transfers the full 255-byte string
                    // immediately. The next input sees the next file byte.
                    IF bytes:Count == 255
                        RETURN BasicValue{dataFile:CodePage:Decode(bytes:ToArray())}
                    ENDIF
                ENDIF
                character := dataFile:ReadByte(cancellation,FALSE)
            ENDDO
            IF character == 13
                ConsumeLineFeed(dataFile,cancellation)
            ENDIF
            RETURN BasicValue{dataFile:CodePage:Decode(bytes:ToArray())}
        ENDIF

        DO WHILE character == 32 .OR. character == 9 .OR. character == 10
            character := dataFile:ReadByte(cancellation,FALSE)
        ENDDO
        VAR quoted := kind == '$' .AND. character == 34
        IF quoted
            character := dataFile:ReadByte(cancellation,FALSE)
        ENDIF
        DO WHILE character >= 0
            IF quoted
                IF character == 34
                    ConsumeSeparator(dataFile,cancellation)
                    EXIT
                ENDIF
            ELSEIF character == 13
                ConsumeLineFeed(dataFile,cancellation)
                EXIT
            ELSEIF character == 44 .OR. character == 10
                EXIT
            ELSEIF kind != '$' .AND. (character == 32 .OR. character == 9)
                ConsumeSeparator(dataFile,cancellation)
                EXIT
            ENDIF
            IF character != 0
                bytes:Add((BYTE)character)
                IF bytes:Count == 255
                    EXIT
                ENDIF
            ENDIF
            character := dataFile:ReadByte(cancellation,FALSE)
        ENDDO
        VAR spelling := dataFile:CodePage:Decode(bytes:ToArray())
        IF kind == '$'
            RETURN BasicValue{IIF(quoted,spelling,spelling:TrimEnd(' '))}
        ENDIF
        RETURN BasicFieldReader.FileNumber(spelling,kind,context,dataFile:CodePage)
    END METHOD

    PRIVATE STATIC METHOD ConsumeSeparator(dataFile AS BasicDataFile, cancellation AS CancellationToken) AS VOID
        VAR character := dataFile:ReadByte(cancellation,FALSE)
        DO WHILE character == 32 .OR. character == 9
            character := dataFile:ReadByte(cancellation,FALSE)
        ENDDO
        IF character == 13
            ConsumeLineFeed(dataFile,cancellation)
        ELSEIF character != 44 .AND. character != 10
            dataFile:Pushback(character)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD ConsumeLineFeed(dataFile AS BasicDataFile, cancellation AS CancellationToken) AS VOID
        IF dataFile:Spec:Device == BasicFileDevice.Keyboard
            dataFile:SkipKeyboardLineFeed()
            RETURN
        ENDIF
        IF dataFile:IsSerial .AND. dataFile:Location() == 0
            dataFile:SkipSerialLineFeed()
            RETURN
        ENDIF
        VAR character := dataFile:ReadByte(cancellation,FALSE)
        IF character != 10
            dataFile:Pushback(character)
        ENDIF
    END METHOD
END CLASS
