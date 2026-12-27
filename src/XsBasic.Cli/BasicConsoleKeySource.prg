USING System
USING System.Text
USING System.Threading
USING XsBasic.Core
NAMESPACE XsBasic.Cli

// Ordinary command entry retains OS editing. AUTO uses cancellable key reads
// so that a break cannot leave a pending cooked read containing a partial line.
INTERNAL SEALED CLASS BasicConsoleKeySource IMPLEMENTS IBasicKeySource, IBasicConsoleLineSource
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT

    PUBLIC METHOD TryRead() AS BasicKeyStroke?
        Monitor.Enter(_gate)
        TRY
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
            DO WHILE Console.KeyAvailable
                Console.ReadKey(TRUE)
            ENDDO
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD WaitUntilReady(cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
    END METHOD

    PUBLIC METHOD ReadAutomaticBody(maximumLength AS INT, cancellation AS CancellationToken) AS STRING
        VAR text := StringBuilder{}
        LOCAL cursor := 0 AS INT
        LOCAL displayed := 0 AS INT
        LOCAL insertMode := TRUE AS LOGIC
        VAR origin := Console.CursorTop*Console.BufferWidth+Console.CursorLeft
        VAR previousControlMode := Console.TreatControlCAsInput
        Console.TreatControlCAsInput := TRUE
        TRY
            DO WHILE TRUE
                VAR key := Read(cancellation)
                cancellation.ThrowIfCancellationRequested()
                IF key == NULL
                    LOOP
                ENDIF
                IF key:IsExtended
                    SWITCH (INT)key:ExtendedCode
                    CASE 0x47 // Home
                        cursor := 0
                    CASE 0x4F // End
                        cursor := text:Length
                    CASE 0x4B // Left
                        cursor := Math.Max(0,cursor-1)
                    CASE 0x4D // Right
                        cursor := Math.Min(text:Length,cursor+1)
                    CASE 0x52 // Insert
                        insertMode := !insertMode
                    CASE 0x53 // Delete
                        IF cursor < text:Length
                            text:Remove(cursor,1)
                        ENDIF
                    END SWITCH
                ELSE
                    SWITCH (INT)key:CharacterCode
                    CASE 3
                        THROW OperationCanceledException{cancellation}
                    CASE 13
                        PositionCursor(origin+text:Length)
                        Console.WriteLine()
                        RETURN text:ToString()
                    CASE 8 // Backspace
                        IF cursor > 0
                            cursor--
                            text:Remove(cursor,1)
                        ENDIF
                    CASE 27 // Escape
                        text:Clear()
                        cursor := 0
                    CASE 26 // Ctrl+Z
                        text:Length := cursor
                    CASE 127 // Delete at cursor
                        IF cursor < text:Length
                            text:Remove(cursor,1)
                        ENDIF
                    CASE 9 // Tab
                        VAR spaces := Math.Min(8-((origin+cursor)%Console.BufferWidth)%8,maximumLength-text:Length)
                        text:Insert(cursor,String{' ',spaces})
                        cursor += spaces
                    OTHERWISE
                        IF key:CharacterCode >= 32
                            VAR character := BasicText.Decode(<BYTE>{key:CharacterCode})
                            IF !insertMode .AND. cursor < text:Length
                                text[cursor] := character[0]
                                cursor++
                            ELSEIF text:Length < maximumLength
                                text:Insert(cursor,character)
                                cursor++
                            ENDIF
                        ENDIF
                    END SWITCH
                ENDIF
                RedrawBody(text,cursor,REF origin,REF displayed)
            ENDDO
        FINALLY
            Console.TreatControlCAsInput := previousControlMode
        END TRY
    END METHOD

    PRIVATE STATIC METHOD RedrawBody(text AS StringBuilder, cursor AS INT, origin REF INT, displayed REF INT) AS VOID
        VAR width := Console.BufferWidth
        VAR length := Math.Max(displayed,text:Length)
        PositionCursor(origin)
        Console.Write(text:ToString()+String{' ',length-text:Length})
        VAR overflowRows := Math.Max(0,(origin+length)/width-Console.BufferHeight+1)
        origin := Math.Max(0,origin-overflowRows*width)
        PositionCursor(origin+cursor)
        displayed := text:Length
    END METHOD

    PRIVATE STATIC METHOD PositionCursor(position AS INT) AS VOID
        VAR width := Console.BufferWidth
        Console.SetCursorPosition(position%width,position/width)
    END METHOD
END CLASS
