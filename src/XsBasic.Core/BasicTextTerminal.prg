USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// Stream I/O and BASIC terminal operations share the session's video state.
PUBLIC SEALED CLASS BasicTextTerminal IMPLEMENTS IBasicOutputDevice
    PRIVATE INITONLY _streamInput AS BasicStreamKeySource?
    PRIVATE INITONLY _consoleEcho AS LOGIC
    PRIVATE INITONLY _consoleLines AS IBasicConsoleLineSource?
    PRIVATE INITONLY _editableConsoleLines AS IBasicEditableConsoleLineSource?
    PRIVATE INITONLY _output AS TextWriter
    PRIVATE INITONLY _screenOutput AS TextWriter
    PRIVATE INITONLY _redirectedOutput AS BasicRedirectedOutput?
    PRIVATE INITONLY _hostInputRedirected AS LOGIC
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE INITONLY _keyboard AS BasicKeyboardDevice
    PRIVATE INITONLY _inputKeyboard AS BasicKeyboardDevice
    PRIVATE INITONLY _publisher AS BasicDisplayPublisher?
    PRIVATE _printers AS BasicPrinters?
    PRIVATE _printerEcho AS LOGIC
    PRIVATE _consoleEditText AS STRING?
    PRIVATE _consoleEditOffset AS INT

    PUBLIC PROPERTY CodePage AS BasicCodePage AUTO GET
    PUBLIC PROPERTY Mode AS BasicDisplayMode => _video:Mode
    INTERNAL PROPERTY Graphics AS BasicGraphicsState => _video:Graphics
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
    INTERNAL PROPERTY StandardOutput AS IBasicOutputDevice => (IBasicOutputDevice)_redirectedOutput ?? SELF
    INTERNAL PROPERTY HasRedirectedOutput AS LOGIC => _redirectedOutput != NULL
    PUBLIC PROPERTY CursorColumn AS INT => _video:CursorColumn
    PUBLIC PROPERTY CursorRow AS INT => _video:CursorRow
    PUBLIC PROPERTY Colorburst AS INT => _video:Colorburst
    PUBLIC PROPERTY KeyDisplayVisible AS LOGIC => _video:KeyDisplayVisible
    PUBLIC PROPERTY BellHandler AS Action?
        GET
            RETURN _video:BellHandler
        END GET
        SET
            _video:BellHandler := VALUE
        END SET
    END PROPERTY

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        SELF(BasicStreamKeySource{input},output,NULL,NULL,BasicVideoProfile.Ega)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, profile AS BasicVideoProfile, codePage := NULL AS BasicCodePage?)
        SELF(BasicStreamKeySource{input,codePage},output,NULL,NULL,profile,codePage := codePage)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, profile AS BasicVideoProfile, clock AS TimeProvider, codePage := NULL AS BasicCodePage?)
        SELF(BasicStreamKeySource{input,codePage},output,NULL,NULL,profile,clock,codePage := codePage)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, publisher AS BasicDisplayPublisher)
        SELF(BasicStreamKeySource{input},output,NULL,publisher,BasicVideoProfile.Ega)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, publisher AS BasicDisplayPublisher, profile AS BasicVideoProfile, codePage := NULL AS BasicCodePage?)
        SELF(BasicStreamKeySource{input,codePage},output,NULL,publisher,profile,codePage := codePage)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, keyboard AS IBasicKeySource)
        SELF(BasicStreamKeySource{input},output,keyboard,NULL,BasicVideoProfile.Ega)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, keyboard AS IBasicKeySource, profile AS BasicVideoProfile, codePage := NULL AS BasicCodePage?)
        SELF(BasicStreamKeySource{input,codePage},output,keyboard,NULL,profile,codePage := codePage)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(keyboard AS IBasicKeySource, output AS TextWriter, publisher AS BasicDisplayPublisher)
        SELF(NULL,output,keyboard,publisher,BasicVideoProfile.Ega)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(keyboard AS IBasicKeySource, output AS TextWriter, publisher AS BasicDisplayPublisher, profile AS BasicVideoProfile, codePage := NULL AS BasicCodePage?)
        SELF(NULL,output,keyboard,publisher,profile,codePage := codePage)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter, profile AS BasicVideoProfile, consoleKeyboard AS IBasicKeySource?, inputRedirected AS LOGIC, screenOutput := NULL AS TextWriter?, outputRedirected := FALSE AS LOGIC, hostRedirection := FALSE AS LOGIC, codePage := NULL AS BasicCodePage?)
        SELF(BasicStreamKeySource{input,codePage},output,IIF(inputRedirected,NULL,consoleKeyboard),NULL,profile,NULL,IIF(inputRedirected,consoleKeyboard,NULL),screenOutput,outputRedirected,hostRedirection .AND. inputRedirected,codePage)
    END CONSTRUCTOR

    PRIVATE CONSTRUCTOR(streamInput AS BasicStreamKeySource?, output AS TextWriter, keyboard AS IBasicKeySource?, publisher AS BasicDisplayPublisher?, profile AS BasicVideoProfile, clock := NULL AS TimeProvider?, attachedKeyboard := NULL AS IBasicKeySource?, screenOutput := NULL AS TextWriter?, outputRedirected := FALSE AS LOGIC, hostInputRedirected := FALSE AS LOGIC, codePage := NULL AS BasicCodePage?)
        SELF:CodePage := codePage ?? BasicCodePage.Default
        _streamInput := streamInput
        _consoleEcho := streamInput != NULL .AND. keyboard != NULL
        _consoleLines := keyboard ASTYPE IBasicConsoleLineSource
        _editableConsoleLines := keyboard ASTYPE IBasicEditableConsoleLineSource
        _output := output
        _hostInputRedirected := hostInputRedirected
        IF outputRedirected
            _redirectedOutput := BasicRedirectedOutput{output,SELF:CodePage}
        ENDIF
        _screenOutput := screenOutput ?? IIF(outputRedirected,TextWriter.Null,output)
        // A pipe is independent of the physical keyboard, even when the
        // process has no attached console to supply keyboard events.
        IF hostInputRedirected .AND. attachedKeyboard == NULL
            attachedKeyboard := BasicStreamKeySource{TextReader.Null,SELF:CodePage}
        ENDIF
        _keyboard := BasicKeyboardDevice{keyboard ?? attachedKeyboard ?? streamInput,SELF:CodePage}
        _inputKeyboard := IIF(attachedKeyboard == NULL,_keyboard,BasicKeyboardDevice{streamInput,SELF:CodePage})
        _video := BasicVideoState{_keyboard:FunctionKeys,profile,clock ?? TimeProvider.System,SELF:CodePage}
        _publisher := publisher
        Graphics:ProgressHandler := SELF:PublishGraphics
        PublishSnapshot(TRUE)
    END CONSTRUCTOR

    PRIVATE METHOD PublishGraphics() AS VOID
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD ReadLine() AS STRING?
        RETURN ReadLine(CancellationToken.None)
    END METHOD

    PUBLIC METHOD ReadLine(cancellation AS CancellationToken) AS STRING?
        RETURN ReadLine(cancellation,FALSE)
    END METHOD

    PUBLIC METHOD ReadLine(cancellation AS CancellationToken, suppressNewline AS LOGIC) AS STRING?
        _output:Flush()
        cancellation.ThrowIfCancellationRequested()
        IF _consoleLines != NULL
            // INPUT's standard output newline is issued by the statement.
            // When stdout is redirected, the keyboard Enter also advances
            // the attached screen independently.
            VAR screenEnter := HasRedirectedOutput .AND. !suppressNewline
            VAR line := ReadPhysicalBody(255,!screenEnter,suppressNewline,cancellation)
            IF screenEnter
                _video:NewLine()
            ENDIF
            RETURN line
        ENDIF
        IF _streamInput != NULL
            PublishSnapshot(TRUE)
            VAR line := _streamInput:ReadLine(cancellation)
            IF _hostInputRedirected .AND. (line == NULL .OR. _streamInput:PhysicalEnd)
                THROW BasicHostInputEndedException{}
            ENDIF
            RETURN line
        ENDIF
        RETURN BasicScreenEditor{_video,_keyboard,_publisher,SELF:EchoEditorByte}:ReadLine(FALSE,suppressNewline,cancellation)
    END METHOD

    PUBLIC METHOD ReadCommandLine(cancellation AS CancellationToken) AS STRING?
        IF _consoleLines != NULL
            RETURN ReadPhysicalBody(255,FALSE,FALSE,cancellation)
        ENDIF
        IF _streamInput != NULL
            _output:Flush()
            PublishSnapshot(TRUE)
            RETURN _streamInput:ReadLine(cancellation)
        ENDIF
        RETURN BasicScreenEditor{_video,_keyboard,_publisher,SELF:EchoEditorByte}:ReadLine(TRUE,FALSE,cancellation)
    END METHOD

    INTERNAL METHOD ReadAutomaticLine(prompt AS STRING, cancellation AS CancellationToken) AS STRING?
        IF StandardOutput:Column != 0
            NewLine()
        ENDIF
        WriteText(prompt)
        IF _streamInput == NULL
            RETURN ReadCommandLine(cancellation)
        ENDIF
        IF _consoleLines != NULL
            RETURN prompt+ReadPhysicalBody(255-prompt:Length,FALSE,FALSE,cancellation)
        ENDIF
        VAR body := ReadCommandLine(cancellation)
        RETURN IIF(body == NULL,NULL,prompt+body)
    END METHOD

    INTERNAL METHOD EndCommandInput(autoEntry AS LOGIC) AS VOID
        IF _hostInputRedirected
            IF autoEntry
                NewLine()
            ENDIF
            RETURN
        ENDIF
        IF _streamInput == NULL .OR. (autoEntry .AND. !_consoleEcho)
            NewLine()
        ELSE
            // The console has already echoed Enter. Advance the virtual screen.
            _video:NewLine()
            IF autoEntry .AND. HasRedirectedOutput
                NewLine()
            ENDIF
            PublishSnapshot(FALSE)
        ENDIF
    END METHOD

    PRIVATE METHOD ReadPhysicalBody(maximumLength AS INT, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, cancellation AS CancellationToken) AS STRING
        _output:Flush()
        _screenOutput:Flush()
        _video:PrepareEditor()
        VAR line := _video:ReadLogicalLine()
        VAR prefixLength := line:CursorOffset
        DO WHILE line:Bytes:Count < prefixLength
            line:Bytes:Add(32)
            line:Attributes:Add(_video:EditorAttribute)
        ENDDO
        VAR initialText := _consoleEditText ?? ""
        VAR cursorOffset := _consoleEditOffset
        _consoleEditText := NULL
        _consoleEditOffset := 0
        VAR limit := Math.Max(0,Math.Min(maximumLength,(BottomRow-TopRow+1)*Width-prefixLength))
        IF initialText:Length > limit
            initialText := initialText:Substring(0,limit)
        ENDIF
        cursorOffset := Math.Clamp(cursorOffset,0,initialText:Length)
        _video:SetEditorActive(TRUE)
        TRY
            VAR bounded := _editableConsoleLines ASTYPE IBasicBoundedConsoleLineSource
            IF bounded != NULL
                VAR prefix := CodePage:Decode(line:Bytes:GetRange(0,prefixLength):ToArray())
                VAR rows := BottomRow-TopRow+1
                RETURN bounded:ReadBoundedBody(initialText,cursorOffset,limit,cancellation,SELF:ReadPhysicalEditorKey,;
                    suppressEnter,keepCursorOnEnter,{ body, cursor => ReflectConsoleBody(line,prefixLength,body,cursor) },;
                    { body => BasicEditorLineLayout.BuildRows(CodePage:Encode(prefix+body),Width,0):Count <= rows })
            ENDIF
            IF _editableConsoleLines != NULL
                RETURN _editableConsoleLines:ReadEditedBody(initialText,cursorOffset,limit,cancellation,SELF:ReadPhysicalEditorKey,suppressEnter,keepCursorOnEnter,{ body, cursor => ReflectConsoleBody(line,prefixLength,body,cursor) })
            ENDIF
            VAR body := _consoleLines:ReadBody(limit,cancellation,SELF:ReadPhysicalEditorKey,suppressEnter)
            ReflectConsoleBody(line,prefixLength,body,body:Length)
            RETURN body
        FINALLY
            _video:SetEditorActive(FALSE)
            PublishSnapshot(TRUE)
        END TRY
    END METHOD

    PRIVATE METHOD ReadPhysicalEditorKey(cancellation AS CancellationToken) AS BasicKeyStroke?
        VAR key := _keyboard:ReadEditorKey(cancellation)
        IF key != NULL .AND. BasicKeyMap.EditorCode(key) == 7
            _video:RingBell()
        ENDIF
        RETURN key
    END METHOD

    PRIVATE METHOD ReflectConsoleBody(line AS BasicLogicalLine, prefixLength AS INT, body AS STRING, cursor AS INT) AS VOID
        VAR oldLength := line:Bytes:Count-prefixLength
        line:Bytes:RemoveRange(prefixLength,oldLength)
        line:Attributes:RemoveRange(prefixLength,oldLength)
        FOREACH character AS BYTE IN CodePage:Encode(body)
            line:Bytes:Add(character)
            line:Attributes:Add(_video:EditorAttribute)
        NEXT
        _video:ReplaceLogicalLine(line,prefixLength+cursor)
        PublishSnapshot(TRUE)
    END METHOD

    INTERNAL METHOD PrepareCommandPrompt() AS VOID
        _video:PrepareEditor()
    END METHOD

    INTERNAL METHOD ShowEditLine(text AS STRING, cursorOffset AS INT) AS VOID
        IF _editableConsoleLines != NULL
            IF Column != 0
                NewScreenLine(_screenOutput)
            ENDIF
            _consoleEditText := text
            _consoleEditOffset := cursorOffset
            RETURN
        ENDIF
        IF Column != 0
            NewLine()
        ENDIF
        WriteText(text)
        IF _streamInput == NULL
            _video:PositionInLine(_video:ReadLogicalLine(),cursorOffset)
            PublishSnapshot(TRUE)
        ELSE
            NewLine()
        ENDIF
    END METHOD

    INTERNAL METHOD DiscardPendingKeys() AS VOID
        _keyboard:DiscardPending()
        IF !Object.ReferenceEquals(_keyboard,_inputKeyboard)
            _inputKeyboard:DiscardPending()
        ENDIF
    END METHOD

    INTERNAL METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        _keyboard:WaitUntilReady(cancellation)
    END METHOD

    INTERNAL METHOD AttachPrinters(printers AS BasicPrinters) AS VOID
        _printers := printers
        _printerEcho := FALSE
        _keyboard:ActionHandler := SELF:HandleKeyboardAction
    END METHOD

    PRIVATE METHOD HandleKeyboardAction(action AS BasicKeyboardAction) AS VOID
        IF _printers == NULL
            RETURN
        ENDIF
        SWITCH action
        CASE BasicKeyboardAction.TogglePrinterEcho
            _printerEcho := !_printerEcho
        CASE BasicKeyboardAction.PrintScreen
            TRY
                VAR printer := _printers:GetPort(1)
                VAR bytes := BYTE[]{Width}
                FOR VAR row := 1 UPTO Mode:Rows
                    FOR VAR column := 0 UPTO Width-1
                        bytes[column] := (BYTE)_video:VisibleScreenValue(row,column+1,FALSE)
                    NEXT
                    printer:WriteText(CodePage:Decode(bytes))
                    printer:NewLine()
                NEXT
                printer:FinishReady()
            CATCH AS IOException
                _printerEcho := FALSE
                THROW
            END TRY
        END SWITCH
    END METHOD

    PRIVATE METHOD EchoEditorByte(character AS BYTE) AS VOID
        IF _printerEcho
            EchoToPrinter(CodePage:Decode(<BYTE>{character}))
        ENDIF
    END METHOD

    PRIVATE METHOD EchoToPrinter(text AS STRING) AS VOID
        IF _printerEcho .AND. _printers != NULL
            TRY
                _printers:GetPort(1):WriteText(text)
            CATCH AS IOException
                _printerEcho := FALSE
                THROW
            END TRY
        ENDIF
    END METHOD

    PUBLIC METHOD Inkey(cancellation AS CancellationToken) AS STRING
        VAR result := _inputKeyboard:Inkey(cancellation)
        CheckPhysicalInputEnd()
        RETURN result
    END METHOD

    INTERNAL METHOD ReadShellKey(cancellation AS CancellationToken) AS STRING
        RETURN _inputKeyboard:Inkey(cancellation)
    END METHOD

    INTERNAL PROPERTY ShellInputRedirected AS LOGIC => _streamInput != NULL .AND. !_consoleEcho
    INTERNAL PROPERTY ShellInputEnded AS LOGIC => ShellInputRedirected .AND. _streamInput:IsEof

    INTERNAL METHOD StandardInputAtEnd(cancellation AS CancellationToken) AS LOGIC
        VAR ended := ShellInputRedirected .AND. _streamInput:AtEnd(cancellation)
        CheckPhysicalInputEnd()
        RETURN ended
    END METHOD

    PRIVATE METHOD CheckPhysicalInputEnd() AS VOID
        IF _hostInputRedirected .AND. _streamInput:PhysicalEnd
            THROW BasicHostInputEndedException{}
        ENDIF
    END METHOD

    INTERNAL METHOD SkipShellLineFeed() AS VOID
        IF ShellInputRedirected
            _streamInput:SkipLineFeed()
        ENDIF
    END METHOD

    PUBLIC METHOD ReadFixed(count AS INT, cancellation AS CancellationToken) AS STRING
        IF count < 1 .OR. count > 255
            THROW BasicRuntimeException{5}
        ENDIF
        _output:Flush()
        PublishSnapshot(TRUE)
        TRY
            RETURN _inputKeyboard:ReadFixed(count,cancellation)
        CATCH ex AS BasicRuntimeException WHEN _hostInputRedirected .AND. ex:Code == 62
            THROW BasicHostInputEndedException{}
        END TRY
    END METHOD

    INTERNAL METHOD ReadFileKey(cancellation AS CancellationToken) AS BasicKeyStroke?
        _output:Flush()
        _screenOutput:Flush()
        PublishSnapshot(TRUE)
        RETURN _keyboard:Read(cancellation)
    END METHOD

    INTERNAL METHOD ReadMachineKey(blocking AS LOGIC, consume AS LOGIC, standardInput AS LOGIC, cancellation AS CancellationToken) AS BasicKeyStroke?
        IF blocking
            _output:Flush()
            _screenOutput:Flush()
            PublishSnapshot(TRUE)
        ENDIF
        RETURN IIF(standardInput,_inputKeyboard,_keyboard):ReadBiosKey(blocking,consume,cancellation)
    END METHOD

    PUBLIC METHOD DefineKey(number AS INT, definition AS STRING) AS VOID
        _keyboard:FunctionKeys:Define(number,definition)
        IF KeyDisplayVisible
            _video:RefreshKeyLabels()
            PublishSnapshot(TRUE)
        ENDIF
    END METHOD

    PUBLIC METHOD SetKeyDisplay(visible AS LOGIC) AS VOID
        _video:SetKeyDisplay(visible)
        PublishSnapshot(TRUE)
    END METHOD

    PUBLIC METHOD ListKeys(cancellation AS CancellationToken) AS VOID
        FOR VAR number := 1 UPTO 10
            cancellation.ThrowIfCancellationRequested()
            WriteText("F"+number:ToString(System.Globalization.CultureInfo.InvariantCulture)+" ")
            VAR definition := _keyboard:FunctionKeys:GetDefinition(number)
            VAR glyphs := BYTE[]{definition:Length}
            FOR VAR index := 0 UPTO definition:Length-1
                glyphs[index] := BasicFunctionKeys.ListGlyph(definition[index])
            NEXT
            IF HasRedirectedOutput
                _redirectedOutput:WriteText(CodePage:Decode(glyphs))
            ELSE
                _output:Write(CodePage:DecodeDisplay(glyphs))
                _video:WriteGlyphBytes(glyphs)
                EchoToPrinter(CodePage:Decode(glyphs))
            ENDIF
            NewLine()
        NEXT
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        IF HasRedirectedOutput
            _redirectedOutput:WriteText(text)
        ELSE
            WriteTerminalText(text,_output)
        ENDIF
    END METHOD

    INTERNAL METHOD WriteScreen(text AS STRING) AS VOID
        WriteTerminalText(text,_screenOutput)
    END METHOD

    INTERNAL METHOD WriteScreenFileByte(character AS BYTE, fileWidth AS INT) AS VOID
        IF _video:ScreenFileNeedsWrap(character,fileWidth)
            WriteScreen(e"\r\n")
        ENDIF
        WriteScreen(CodePage:Decode(<BYTE>{character}))
    END METHOD

    PRIVATE METHOD WriteTerminalText(text AS STRING, writer AS TextWriter) AS VOID
        VAR bytes := CodePage:Encode(text)
        writer:Write(CodePage:DecodeDisplay(bytes))
        _video:WriteBytes(bytes)
        EchoToPrinter(text)
        PublishSnapshot(FALSE)
    END METHOD

    INTERNAL METHOD WriteRawConsole(bytes AS BYTE[]) AS VOID
        _screenOutput:Write(CodePage:DecodeDisplay(bytes))
        _video:WriteRawConsole(bytes)
        PublishSnapshot(FALSE)
    END METHOD

    INTERNAL METHOD WriteMachineConsole(bytes AS BYTE[]) AS VOID
        IF HasRedirectedOutput
            _redirectedOutput:WriteText(CodePage:Decode(bytes))
        ELSE
            WriteRawConsole(bytes)
        ENDIF
    END METHOD

    INTERNAL METHOD WriteBiosTeletype(pageNumber AS INT, character AS BYTE, color AS BYTE, cancellation AS CancellationToken) AS VOID
        IF pageNumber == _video:VisiblePage
            _screenOutput:Write(CodePage:DecodeDisplay(<BYTE>{character}))
        ENDIF
        _video:BiosTeletype(pageNumber,character,color,cancellation)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        IF HasRedirectedOutput
            _redirectedOutput:NewLine()
            RETURN
        ENDIF
        NewScreenLine(_output)
    END METHOD

    PRIVATE METHOD NewScreenLine(writer AS TextWriter) AS VOID
        writer:WriteLine()
        _video:NewLine()
        EchoToPrinter(e"\r\n")
        PublishSnapshot(FALSE)
    END METHOD

    INTERNAL METHOD WriteDiagnostic(text AS STRING, startNewLine := FALSE AS LOGIC) AS VOID
        IF HasRedirectedOutput
            IF Column != 0
                NewScreenLine(_screenOutput)
            ENDIF
            WriteScreen(text)
            NewScreenLine(_screenOutput)
            _screenOutput:Flush()
        ELSEIF !Object.ReferenceEquals(_screenOutput,_output)
            IF startNewLine
                _screenOutput:WriteLine()
            ENDIF
            _screenOutput:WriteLine(text)
            _screenOutput:Flush()
        ENDIF
        IF startNewLine
            NewLine()
        ENDIF
        WriteText(text)
        NewLine()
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
        IF mode != 0
            THROW BasicRuntimeException{5}
        ENDIF
        SelectScreen(mode,colorburst,active,visible)
    END METHOD

    PUBLIC METHOD SelectScreen(mode AS INT, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        _video:SelectScreen(mode,colorburst,active,visible)
        PublishSnapshot(TRUE)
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

    PUBLIC METHOD ResetPalette() AS VOID
        _video:ResetPalette()
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD AssignPalette(attribute AS INT, colorNumber AS INT) AS VOID
        _video:AssignPalette(attribute,colorNumber)
        PublishSnapshot(FALSE)
    END METHOD

    INTERNAL PROPERTY PaletteEntryCount AS INT => _video:PaletteEntryCount
    INTERNAL PROPERTY Video AS BasicVideoState => _video
    INTERNAL PROPERTY Keyboard AS BasicKeyboardDevice => _keyboard

    INTERNAL METHOD AssignPalette(colors AS INT[]) AS VOID
        _video:AssignPalette(colors)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        _video:SetView(first,last)
        PublishSnapshot(FALSE)
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:ScreenValue(row,column,attribute)
    END METHOD

    INTERNAL METHOD QueryScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:QueryScreenValue(row,column,attribute)
    END METHOD

    PUBLIC METHOD CaptureSnapshot() AS BasicTextSnapshot
        RETURN _video:CaptureSnapshot()
    END METHOD

    PUBLIC METHOD CaptureDisplaySnapshot() AS BasicDisplaySnapshot
        RETURN _video:CaptureDisplaySnapshot()
    END METHOD

    PUBLIC METHOD PublishSnapshot(force AS LOGIC) AS VOID
        IF _publisher != NULL
            _publisher:Publish(_video,force)
        ENDIF
    END METHOD
END CLASS
