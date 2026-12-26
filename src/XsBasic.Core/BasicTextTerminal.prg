USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// Stream I/O and BASIC terminal operations share the session's video state.
PUBLIC SEALED CLASS BasicTextTerminal
    PRIVATE INITONLY _streamInput AS BasicStreamKeySource?
    PRIVATE INITONLY _output AS TextWriter
    PRIVATE INITONLY _video := BasicVideoState{} AS BasicVideoState
    PRIVATE INITONLY _keyboard AS BasicKeyboardDevice
    PRIVATE INITONLY _publisher AS BasicDisplayPublisher?

    PUBLIC PROPERTY ActivePage AS INT => _video:ActivePage
    PUBLIC PROPERTY VisiblePage AS INT => _video:VisiblePage
    PUBLIC PROPERTY PageCount AS INT => _video:PageCount
    PUBLIC PROPERTY Width AS INT => _video:Width
    PUBLIC PROPERTY TopRow AS INT => _video:TopRow
    PUBLIC PROPERTY BottomRow AS INT => _video:BottomRow
    PUBLIC PROPERTY Foreground AS INT => _video:Foreground
    PUBLIC PROPERTY Background AS INT => _video:Background
    PUBLIC PROPERTY Border AS INT => _video:Border
    PUBLIC PROPERTY CursorVisible AS LOGIC => _video:CursorVisible
    PUBLIC PROPERTY CursorStart AS INT => _video:CursorStart
    PUBLIC PROPERTY CursorEnd AS INT => _video:CursorEnd
    PUBLIC PROPERTY Column AS INT => _video:Column
    PUBLIC PROPERTY CursorColumn AS INT => _video:CursorColumn
    PUBLIC PROPERTY CursorRow AS INT => _video:CursorRow
    PUBLIC PROPERTY Colorburst AS INT => _video:Colorburst

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        SELF(BasicStreamKeySource{input},output,NULL,NULL)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, publisher AS BasicDisplayPublisher)
        SELF(BasicStreamKeySource{input},output,NULL,publisher)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, keyboard AS IBasicKeySource)
        SELF(BasicStreamKeySource{input},output,keyboard,NULL)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(keyboard AS IBasicKeySource, output AS TextWriter, publisher AS BasicDisplayPublisher)
        SELF(NULL,output,keyboard,publisher)
    END CONSTRUCTOR

    PRIVATE CONSTRUCTOR(streamInput AS BasicStreamKeySource?, output AS TextWriter, keyboard AS IBasicKeySource?, publisher AS BasicDisplayPublisher?)
        _streamInput := streamInput
        _output := output
        _keyboard := BasicKeyboardDevice{keyboard ?? streamInput}
        _publisher := publisher
        PublishSnapshot(TRUE)
    END CONSTRUCTOR

    PUBLIC METHOD ReadLine() AS STRING?
        RETURN ReadLine(CancellationToken.None)
    END METHOD

    PUBLIC METHOD ReadLine(cancellation AS CancellationToken) AS STRING?
        _output:Flush()
        cancellation.ThrowIfCancellationRequested()
        IF _streamInput != NULL
            PublishSnapshot(TRUE)
            RETURN _streamInput:ReadLine(cancellation)
        ENDIF
        _video:SetEditorActive(TRUE)
        PublishSnapshot(TRUE)
        TRY
            RETURN ReadKeyboardLine(cancellation)
        FINALLY
            _video:SetEditorActive(FALSE)
            PublishSnapshot(TRUE)
        END TRY
    END METHOD

    PRIVATE METHOD ReadKeyboardLine(cancellation AS CancellationToken) AS STRING?
        VAR entered := List<BYTE>{}
        DO WHILE TRUE
            VAR key := _keyboard:Read(cancellation)
            IF key == NULL
                RETURN NULL
            ENDIF
            IF key:IsExtended
                LOOP
            ENDIF
            VAR code := key:CharacterCode
            SWITCH (INT)code
            CASE 13
                RETURN BasicText.Decode(entered:ToArray())
            CASE 8
                IF entered:Count > 0
                    entered:RemoveAt(entered:Count-1)
                    _video:EraseInputCharacter()
                    PublishSnapshot(TRUE)
                ENDIF
            OTHERWISE
                IF code >= 32 .AND. entered:Count < 255
                    entered:Add(code)
                    _video:WriteBytes(<BYTE>{code})
                    PublishSnapshot(TRUE)
                ENDIF
            END SWITCH
        ENDDO
    END METHOD

    INTERNAL METHOD EndCommandInput() AS VOID
        IF _streamInput == NULL
            NewLine()
        ELSE
            // The console has already echoed Enter. Advance the virtual screen.
            _video:NewLine()
            PublishSnapshot(FALSE)
        ENDIF
    END METHOD

    INTERNAL METHOD DiscardPendingKeys() AS VOID
        _keyboard:DiscardPending()
    END METHOD

    INTERNAL METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        _keyboard:WaitUntilReady(cancellation)
    END METHOD

    PUBLIC METHOD Inkey(cancellation AS CancellationToken) AS STRING
        RETURN _keyboard:Inkey(cancellation)
    END METHOD

    PUBLIC METHOD ReadFixed(count AS INT, cancellation AS CancellationToken) AS STRING
        IF count < 1 .OR. count > 255
            THROW BasicRuntimeException{5}
        ENDIF
        _output:Flush()
        PublishSnapshot(TRUE)
        RETURN _keyboard:ReadFixed(count,cancellation)
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        VAR bytes := BasicText.Encode(text)
        _output:Write(text)
        _video:WriteBytes(bytes)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _output:WriteLine()
        _video:NewLine()
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD Clear(mode AS INT) AS VOID
        _video:Clear(mode)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        _video:SetWidth(columns)
        PublishSnapshot(TRUE)
    END METHOD

    PUBLIC METHOD SelectTextScreen(mode AS INT, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        _video:SelectTextScreen(mode,colorburst,active,visible)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD CopyPage(source AS INT, destination AS INT) AS VOID
        _video:CopyPage(source,destination)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD VisibleScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:VisibleScreenValue(row,column,attribute)
    END METHOD

    PUBLIC METHOD Locate(row AS INT, column AS INT, visible AS INT, cursorStart AS INT, cursorEnd AS INT) AS VOID
        _video:Locate(row,column,visible,cursorStart,cursorEnd)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD SetColor(fore AS INT, back AS INT, borderColor AS INT) AS VOID
        _video:SetColor(fore,back,borderColor)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        _video:SetView(first,last)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:ScreenValue(row,column,attribute)
    END METHOD

    PUBLIC METHOD CaptureSnapshot() AS BasicTextSnapshot
        RETURN _video:CaptureSnapshot()
    END METHOD

    PUBLIC METHOD PublishSnapshot(force AS LOGIC) AS VOID
        IF _publisher != NULL
            _publisher:Publish(_video,force)
        ENDIF
    END METHOD
END CLASS
