USING System
USING System.Text
USING System.Threading
USING System.Runtime.InteropServices
USING System.Collections.Concurrent
USING Microsoft.Win32.SafeHandles
USING XsBasic.Core
NAMESPACE XsBasic.Cli

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicConsoleInputRecord
    PUBLIC EventType AS WORD
    PUBLIC Padding AS WORD
    PUBLIC KeyDown AS INT
    PUBLIC RepeatCount AS WORD
    PUBLIC VirtualKey AS WORD
    PUBLIC ScanCode AS WORD
    PUBLIC UnicodeCharacter AS WORD
    PUBLIC ControlState AS DWORD
END STRUCT

// The physical console's line editor and keyboard functions share native
// key records, including release and modifier state. Redirected streams use
// BasicStreamKeySource and keep their original line-reading behavior.
INTERNAL SEALED CLASS BasicConsoleKeySource IMPLEMENTS IBasicKeySource, IBasicConsoleLineSource, IBasicBoundedConsoleLineSource, IDisposable
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE _repeated AS BasicKeyStroke?
    PRIVATE _repeatCount AS INT
    PRIVATE _shiftMask AS BYTE
    PRIVATE INITONLY _hostKeys := ConcurrentQueue<BasicKeyStroke>{} AS ConcurrentQueue<BasicKeyStroke>
    PRIVATE INITONLY _attached AS SafeFileHandle?
    PRIVATE INITONLY _screen AS BasicConsoleScreen?

    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetStdHandle(number AS INT) AS IntPtr
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetNumberOfConsoleInputEvents(handle AS IntPtr, count OUT DWORD) AS LOGIC
    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,SetLastError := TRUE,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD ReadConsoleInputW(handle AS IntPtr, inputRecord OUT BasicConsoleInputRecord, count AS DWORD, actual OUT DWORD) AS LOGIC

    INTERNAL CONSTRUCTOR(attached := NULL AS SafeFileHandle?, screen := NULL AS BasicConsoleScreen?)
        _attached := attached
        _screen := screen
    END CONSTRUCTOR

    INTERNAL STATIC METHOD OpenAttached() AS BasicConsoleKeySource?
        VAR handle := BasicAttachedConsole.OpenDevice("CONIN$",0x80000000U)
        IF handle == NULL
            RETURN NULL
        ENDIF
        IF !GetNumberOfConsoleInputEvents(handle:DangerousGetHandle(),OUT VAR _)
            handle:Dispose()
            RETURN NULL
        ENDIF
        RETURN BasicConsoleKeySource{handle}
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        _attached?:Dispose()
    END METHOD

    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        Monitor.Enter(_gate)
        TRY
            IF _hostKeys:TryDequeue(OUT VAR hostKey)
                RETURN hostKey
            ENDIF
            IF _repeatCount > 0
                _repeatCount--
                RETURN _repeated
            ENDIF
            IF OperatingSystem.IsWindows()
                VAR handle := IIF(_attached == NULL,GetStdHandle(-10),_attached:DangerousGetHandle())
                IF GetNumberOfConsoleInputEvents(handle,OUT VAR available)
                    DO WHILE available > 0
                        IF !ReadConsoleInputW(handle,OUT VAR inputRecord,1,OUT VAR actual) .OR. actual == 0
                            RETURN NULL
                        ENDIF
                        IF inputRecord:EventType == 1
                            VAR rawKey := Translate(inputRecord)
                            _repeated := rawKey
                            _repeatCount := Math.Max(0,(INT)inputRecord:RepeatCount-1)
                            RETURN rawKey
                        ENDIF
                        IF !GetNumberOfConsoleInputEvents(handle,OUT available)
                            RETURN NULL
                        ENDIF
                    ENDDO
                    RETURN NULL
                ENDIF
            ENDIF
            IF _attached != NULL
                RETURN NULL
            ENDIF
            IF !Console.KeyAvailable
                RETURN NULL
            ENDIF
            VAR key := Console.ReadKey(TRUE)
            VAR flags := (BYTE)(IIF((key:Modifiers & ConsoleModifiers.Shift) != 0,1,0) | IIF((key:Modifiers & ConsoleModifiers.Control) != 0,4,0) | IIF((key:Modifiers & ConsoleModifiers.Alt) != 0,8,0))
            RETURN BasicKeyMap.FromKey((INT)key:Key,key:KeyChar,flags,0)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD BreakStroke() AS BasicKeyStroke
        VAR flags := (BYTE)4
        IF OperatingSystem.IsWindows()
            flags := (BYTE)(4 | IIF(Console.NumberLock,32,0) | IIF(Console.CapsLock,64,0))
        ENDIF
        RETURN BasicKeyStroke{0,70,4,0,flags,FALSE,TRUE}
    END METHOD

    INTERNAL METHOD PostHostKey(key AS BasicKeyStroke) AS VOID
        _hostKeys:Enqueue(key)
    END METHOD

    PRIVATE METHOD Translate(inputRecord AS BasicConsoleInputRecord) AS BasicKeyStroke
        VAR state := inputRecord:ControlState
        VAR scan := (BYTE)(inputRecord:ScanCode & 255)
        VAR down := inputRecord:KeyDown != 0
        IF scan == 0x2A .OR. scan == 0x36
            VAR shiftBit := (BYTE)IIF(scan == 0x2A,2,1)
            _shiftMask := (BYTE)IIF(down,_shiftMask | shiftBit,_shiftMask & (255 ~ shiftBit))
        ENDIF
        VAR modifiers := (BYTE)(IIF((state & 16) != 0,1,0) | IIF((state & 12) != 0,4,0) | IIF((state & 3) != 0,8,0))
        VAR physical := (BYTE)((modifiers & 12) | IIF((state & 16) != 0,IIF(_shiftMask == 0,3,_shiftMask),0) | IIF((state & 64) != 0,16,0) | IIF((state & 32) != 0,32,0) | IIF((state & 128) != 0,64,0) | IIF((state & 256) != 0,128,0))
        IF !down
            RETURN BasicKeyStroke{0,scan,modifiers,0,physical,TRUE,TRUE}
        ENDIF
        VAR translated := BasicKeyMap.FromKey(inputRecord:VirtualKey,(CHAR)inputRecord:UnicodeCharacter,modifiers,scan)
        RETURN translated?:WithPhysicalMetadata(physical) ?? BasicKeyStroke{0,scan,modifiers,0,physical,FALSE,TRUE}
    END METHOD

    PUBLIC METHOD Read(cancellation AS CancellationToken) AS BasicKeyStroke?
        DO WHILE TRUE
            cancellation.ThrowIfCancellationRequested()
            VAR key := TryRead()
            IF key != NULL
                RETURN key
            ENDIF
            cancellation:WaitHandle:WaitOne(15)
        ENDDO
    END METHOD

    PUBLIC METHOD DiscardPending() AS VOID
        Monitor.Enter(_gate)
        TRY
            _repeatCount := 0
            DO WHILE TryRead() != NULL
                _repeatCount := 0
            ENDDO
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
    END METHOD

    PUBLIC METHOD ReadBody(maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC) AS STRING
        RETURN ReadEditedBody("",0,maximumLength,cancellation,readKey,suppressEnter,FALSE,NULL)
    END METHOD

    PUBLIC METHOD ReadEditedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?) AS STRING
        RETURN ReadBoundedBody(initialText,cursorOffset,maximumLength,cancellation,readKey,suppressEnter,keepCursorOnEnter,update,{ body => TRUE })
    END METHOD

    PUBLIC METHOD ReadBoundedBody(initialText AS STRING, cursorOffset AS INT, maximumLength AS INT, cancellation AS CancellationToken, readKey AS Func<CancellationToken,BasicKeyStroke?>, suppressEnter AS LOGIC, keepCursorOnEnter AS LOGIC, update AS Action<STRING,INT>?, fits AS Func<STRING,LOGIC>) AS STRING
        VAR text := StringBuilder{initialText}
        LOCAL cursor := cursorOffset AS INT
        LOCAL displayed := 0 AS INT
        LOCAL insertMode := FALSE AS LOGIC
        VAR interactiveOutput := _screen != NULL .OR. !Console.IsOutputRedirected
        VAR origin := IIF(interactiveOutput,CursorPosition(),0)
        VAR width := BufferWidth()
        VAR layout := BasicEditorLineLayout{initialText,width,origin%width}
        VAR previousControlMode := Console.TreatControlCAsInput
        Console.TreatControlCAsInput := TRUE
        TRY
            IF interactiveOutput
                RedrawBody(layout,cursor,REF origin,REF displayed)
            ENDIF
            update?:Invoke(text:ToString(),cursor)
            DO WHILE TRUE
                VAR key := readKey(cancellation)
                cancellation.ThrowIfCancellationRequested()
                IF key == NULL
                    RETURN text:ToString()
                ENDIF
                VAR previousText := text:ToString()
                VAR previousCursor := cursor
                VAR currentWidth := BufferWidth()
                IF currentWidth != width
                    width := currentWidth
                    VAR resized := BasicEditorLineLayout{previousText,width,Math.Min(layout:FirstColumn,width-1)}
                    origin := IIF(interactiveOutput,Math.Max(0,CursorPosition()-resized:CellOffset(cursor)),0)
                    layout := BasicEditorLineLayout{previousText,width,origin%width}
                ENDIF
                VAR code := BasicKeyMap.EditorCode(key)
                SWITCH code
                CASE 3
                    THROW OperationCanceledException{cancellation}
                CASE 13
                    IF !keepCursorOnEnter
                        cursor := text:Length
                    ENDIF
                    update?:Invoke(text:ToString(),cursor)
                    IF interactiveOutput
                        PositionBodyCursor(layout,cursor,origin)
                        IF !suppressEnter
                            WriteScreen(Environment.NewLine)
                        ENDIF
                    ENDIF
                    RETURN text:ToString()
                CASE 11 // Home
                    cursor := 0
                    insertMode := FALSE
                CASE 14 // End
                    cursor := text:Length
                    insertMode := FALSE
                CASE 29 // Left
                    cursor := Math.Max(0,cursor-1)
                    insertMode := FALSE
                CASE 28 // Right
                    cursor := Math.Min(text:Length,cursor+1)
                    insertMode := FALSE
                CASE 30 // Up within the console line body
                    cursor := layout:OffsetAtCell(layout:CellOffset(cursor)-width)
                    insertMode := FALSE
                CASE 31 // Down
                    cursor := layout:OffsetAtCell(layout:CellOffset(cursor)+width)
                    insertMode := FALSE
                CASE 2 // Ctrl+Left
                    cursor := PreviousWord(text,cursor)
                    insertMode := FALSE
                CASE 6 // Ctrl+Right
                    cursor := NextWord(text,cursor)
                    insertMode := FALSE
                CASE 18 // Insert
                    insertMode := !insertMode
                CASE 8
                    IF cursor > 0
                        cursor--
                        text:Remove(cursor,1)
                    ENDIF
                CASE 21
                CASE 27
                CASE 12
                    text:Clear()
                    cursor := 0
                    insertMode := FALSE
                CASE 5
                    text:Length := cursor
                    insertMode := FALSE
                CASE 26
                    text:Length := cursor
                CASE 127
                    IF cursor < text:Length
                        text:Remove(cursor,1)
                    ENDIF
                CASE 23
                    text:Remove(cursor,NextWord(text,cursor)-cursor)
                CASE 7
                    // BasicTextTerminal delivers the bell to the session.
                    insertMode := FALSE
                CASE 9
                    VAR spaces := 8-layout:ColumnAt(cursor)%8
                    IF insertMode
                        VAR count := Math.Max(0,Math.Min(spaces,maximumLength-text:Length))
                        text:Insert(cursor,String{' ',count})
                        cursor += count
                    ELSE
                        VAR target := layout:CellOffset(cursor)+spaces
                        IF target > layout:DisplayCells:Length
                            VAR count := Math.Max(0,Math.Min(target-layout:DisplayCells:Length,maximumLength-text:Length))
                            text:Append(' ',count)
                            cursor := text:Length
                        ELSE
                            cursor := layout:OffsetAtCell(target)
                        ENDIF
                    ENDIF
                CASE 10
                    VAR physicalEnd := layout:PhysicalEnd(cursor)
                    VAR splitLine := insertMode .AND. cursor < physicalEnd
                    VAR following := IIF(splitLine,cursor,physicalEnd)
                    IF !splitLine .AND. following < text:Length .AND. text[following] == (CHAR)10
                        cursor := following+1
                    ELSEIF text:Length < maximumLength
                        text:Insert(following,(CHAR)10)
                        cursor := following+1
                    ENDIF
                OTHERWISE
                    IF code >= 32
                        VAR character := BasicText.Decode(<BYTE>{(BYTE)code})
                        IF !insertMode .AND. cursor < text:Length .AND. text[cursor] != (CHAR)10
                            text[cursor] := character[0]
                            cursor++
                        ELSEIF text:Length < maximumLength
                            text:Insert(cursor,character)
                            cursor++
                        ENDIF
                    ENDIF
                END SWITCH
                VAR candidate := text:ToString()
                IF candidate != previousText
                    VAR updated := BasicEditorLineLayout{candidate,width,origin%width}
                    IF !fits:Invoke(candidate) .OR. (interactiveOutput .AND. updated:DisplayCells:Length >= BufferHeight()*width-updated:FirstColumn)
                        text:Clear():Append(previousText)
                        cursor := previousCursor
                    ELSE
                        layout := updated
                    ENDIF
                ENDIF
                IF interactiveOutput
                    RedrawBody(layout,cursor,REF origin,REF displayed)
                ENDIF
                update?:Invoke(text:ToString(),cursor)
            ENDDO
        FINALLY
            Console.TreatControlCAsInput := previousControlMode
        END TRY
    END METHOD

    PRIVATE METHOD RedrawBody(layout AS BasicEditorLineLayout, cursor AS INT, origin REF INT, displayed REF INT) AS VOID
        VAR width := layout:Width
        VAR length := Math.Max(displayed,layout:DisplayCells:Length)
        PositionCursor(origin)
        WriteScreen(layout:DisplayCells+String{' ',length-layout:DisplayCells:Length})
        VAR overflowRows := Math.Max(0,(origin+length)/width-BufferHeight()+1)
        origin := Math.Max(layout:FirstColumn,origin-overflowRows*width)
        PositionBodyCursor(layout,cursor,origin)
        displayed := layout:DisplayCells:Length
    END METHOD

    PRIVATE METHOD PositionBodyCursor(layout AS BasicEditorLineLayout, cursor AS INT, origin AS INT) AS VOID
        PositionCursor(Math.Min(origin+layout:CellOffset(cursor),BufferHeight()*layout:Width-1))
    END METHOD

    PRIVATE METHOD BufferHeight() AS INT
        RETURN IIF(_screen == NULL,Console.BufferHeight,(INT)_screen:BufferInfo():Size:Y)
    END METHOD

    PRIVATE METHOD BufferWidth() AS INT
        RETURN IIF(_screen != NULL,(INT)_screen:BufferInfo():Size:X,IIF(Console.IsOutputRedirected,80,Console.BufferWidth))
    END METHOD

    PRIVATE METHOD CursorPosition() AS INT
        IF _screen != NULL
            VAR info := _screen:BufferInfo()
            RETURN info:Cursor:Y*info:Size:X+info:Cursor:X
        ENDIF
        RETURN Console.CursorTop*Console.BufferWidth+Console.CursorLeft
    END METHOD

    PRIVATE METHOD WriteScreen(text AS STRING) AS VOID
        IF _screen != NULL
            _screen:Write(text)
        ELSE
            Console.Write(text)
        ENDIF
    END METHOD

    PRIVATE METHOD PositionCursor(position AS INT) AS VOID
        IF _screen != NULL
            _screen:PositionCursor(position)
        ELSE
            VAR width := Console.BufferWidth
            Console.SetCursorPosition(position%width,position/width)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD PreviousWord(text AS StringBuilder, cursor AS INT) AS INT
        DO WHILE cursor > 0 .AND. !IsWord(text[cursor-1])
            cursor--
        ENDDO
        DO WHILE cursor > 0 .AND. IsWord(text[cursor-1])
            cursor--
        ENDDO
        RETURN cursor
    END METHOD

    PRIVATE STATIC METHOD NextWord(text AS StringBuilder, cursor AS INT) AS INT
        DO WHILE cursor < text:Length .AND. IsWord(text[cursor])
            cursor++
        ENDDO
        DO WHILE cursor < text:Length .AND. !IsWord(text[cursor])
            cursor++
        ENDDO
        RETURN cursor
    END METHOD

    PRIVATE STATIC METHOD IsWord(character AS CHAR) AS LOGIC
        RETURN Char.IsAsciiLetterOrDigit(character)
    END METHOD
END CLASS
