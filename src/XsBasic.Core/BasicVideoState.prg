USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicLineTerminator
    EndOfLine
    Wrap
    LineFeed
END ENUM

INTERNAL SEALED CLASS BasicLogicalLine
    PUBLIC PROPERTY FirstRow AS INT AUTO GET SET
    PUBLIC PROPERTY LastRow AS INT AUTO GET SET
    PUBLIC PROPERTY CursorOffset AS INT AUTO GET SET
    PUBLIC PROPERTY PhysicalEndOffset AS INT AUTO GET SET
    PUBLIC PROPERTY Bytes AS List<BYTE> AUTO GET := List<BYTE>{}
    PUBLIC PROPERTY Attributes AS List<BYTE> AUTO GET := List<BYTE>{}

    PUBLIC CONSTRUCTOR(firstRow AS INT)
        SELF:FirstRow := firstRow
        SELF:LastRow := firstRow
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicLineLayoutRow
    PUBLIC PROPERTY Offset AS INT AUTO GET
    PUBLIC PROPERTY Count AS INT AUTO GET
    PUBLIC PROPERTY Terminator AS BasicLineTerminator AUTO GET

    PUBLIC CONSTRUCTOR(offset AS INT, count AS INT, terminator AS BasicLineTerminator)
        SELF:Offset := offset
        SELF:Count := count
        SELF:Terminator := terminator
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    PRIVATE _mode AS BasicDisplayMode
    PUBLIC PROPERTY Mode AS BasicDisplayMode => _mode
    PUBLIC PROPERTY Graphics AS BasicGraphicsState AUTO GET
    PRIVATE INITONLY _memory AS BasicVideoMemory
    INTERNAL PROPERTY Ports AS BasicVideoPorts AUTO GET
    PUBLIC PROPERTY Revision AS INT64 AUTO GET PRIVATE SET
    PRIVATE _editorActive AS LOGIC
    PRIVATE _insertMode AS LOGIC
    PRIVATE INITONLY _functionKeys AS BasicFunctionKeys
    PRIVATE INITONLY _codePage AS BasicCodePage
    PRIVATE _keyLabelBank AS INT
    PUBLIC PROPERTY KeyDisplayVisible AS LOGIC AUTO GET PRIVATE SET := TRUE
    PRIVATE _pages AS BasicVideoPage[]
    PRIVATE _palette AS BasicPaletteState
    PRIVATE _colorburst AS INT
    PRIVATE _lastWasCr AS LOGIC
    PUBLIC PROPERTY ActivePage AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY VisiblePage AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY PageCount AS INT
        GET
            RETURN _pages:Length
        END GET
    END PROPERTY
    PRIVATE PROPERTY CurrentPage AS BasicVideoPage
        GET
            RETURN _pages[ActivePage]
        END GET
    END PROPERTY
    PRIVATE PROPERTY _row AS INT
        GET
            RETURN CurrentPage:Row
        END GET
        SET
            CurrentPage:Row := VALUE
            Ports:BasicCursorChanged(FALSE)
            RefreshBiosCursor(ActivePage)
        END SET
    END PROPERTY
    PRIVATE PROPERTY _column AS INT
        GET
            RETURN CurrentPage:Column
        END GET
        SET
            CurrentPage:Column := VALUE
            Ports:BasicCursorChanged(FALSE)
            RefreshBiosCursor(ActivePage)
        END SET
    END PROPERTY
    PUBLIC PROPERTY Width AS INT => _mode:Columns
    PUBLIC PROPERTY TopRow AS INT AUTO GET PRIVATE SET := 1
    PUBLIC PROPERTY BottomRow AS INT AUTO GET PRIVATE SET := 24
    PUBLIC PROPERTY Foreground AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY Background AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY Border AS INT AUTO GET PRIVATE SET := 0
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET PRIVATE SET := 6
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET PRIVATE SET := 7
    PUBLIC PROPERTY BellHandler AS Action? AUTO GET SET

    PUBLIC CONSTRUCTOR(functionKeys AS BasicFunctionKeys, profile AS BasicVideoProfile, clock AS TimeProvider, codePage := NULL AS BasicCodePage?)
        _functionKeys := functionKeys
        _codePage := codePage ?? BasicCodePage.Default
        _mode := profile:GetMode(0,80,_codePage)
        _memory := BasicVideoMemory{_mode}
        Ports := BasicVideoPorts{SELF,_memory,clock}
        _palette := BasicPaletteState{_mode,_colorburst}
        Graphics := BasicGraphicsState{SELF}
        CursorStart := _mode:CellHeight-2
        CursorEnd := _mode:CellHeight-1
        ResetPages(0,0,TRUE)
    END CONSTRUCTOR

    PUBLIC PROPERTY Column AS INT
        GET
            RETURN Math.Min(_column,Width-1)
        END GET
    END PROPERTY

    PUBLIC PROPERTY CursorColumn AS INT
        GET
            RETURN IIF(_column == Width,1,_column+1)
        END GET
    END PROPERTY

    PUBLIC PROPERTY CursorRow AS INT
        GET
            RETURN IIF(_column == Width .AND. _row < BottomRow,_row+1,_row)
        END GET
    END PROPERTY

    PRIVATE PROPERTY AttributeByte AS BYTE
        GET
            IF _mode:IsGraphics
                RETURN (BYTE)Foreground
            ENDIF
            RETURN (BYTE)((Foreground%16)+Background*16+IIF(Foreground>=16,128,0))
        END GET
    END PROPERTY

    INTERNAL METHOD ScreenFileNeedsWrap(character AS BYTE, fileWidth AS INT) AS LOGIC
        // GIOSCN SCNOL1/SCNOL2 filters CR/LF before testing the named
        // screen file's width. SCNSCR also exempts the last physical
        // column, which the screen driver handles with its own wrap rule.
        RETURN fileWidth < Width .AND. _column >= fileWidth .AND. _column+1 != Width .AND. ;
            character != 13 .AND. (character != 10 .OR. !_lastWasCr)
    END METHOD

    PUBLIC METHOD WriteBytes(bytes AS BYTE[]) AS VOID
        IF bytes:Length == 0
            RETURN
        ENDIF
        FOREACH character AS BYTE IN bytes
            VAR followsCr := _lastWasCr
            _lastWasCr := character == (BYTE)13
            SWITCH (INT)character
            CASE 13
                // GIOSCN SCNOL1 maps CR to CR/LF and consumes a following LF.
                CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
                _column := 0
                AdvanceRow()
            CASE 10
                IF !followsCr
                    IF _column == Width
                        // SCNDRV LFWRAP reserves a terminator cell on a
                        // new physical row when the preceding row is full.
                        CurrentPage:Terminators[_row-1] := BasicLineTerminator.Wrap
                        _column := 0
                        IF _row < BottomRow
                            VAR movable := BottomRow-_row-1
                            IF movable > 0
                                CopyRows(_row+1,_row+2,movable)
                            ENDIF
                            BlankRows(_row+1,_row+1)
                        ENDIF
                        AdvanceRow()
                    ENDIF
                    CurrentPage:Lengths[_row-1] := Math.Max(CurrentPage:Lengths[_row-1],_column)
                    CurrentPage:Terminators[_row-1] := BasicLineTerminator.LineFeed
                    _column := 0
                    AdvanceRow()
                ENDIF
            CASE 8
                ErasePreviousCharacter()
            CASE 9
                AdvanceTab()
            CASE 11
                _row := TopRow
                _column := 0
            CASE 12
                Clear(2)
            CASE 28
                IF _column < Width-1
                    _column++
                ELSEIF _row < BottomRow
                    _row++
                    _column := 0
                ENDIF
            CASE 29
                IF _column > 0
                    _column--
                ELSEIF _row > TopRow
                    _row--
                    _column := Width-1
                ENDIF
            CASE 30
                _row := Math.Max(TopRow,_row-1)
            CASE 31
                _row := Math.Min(BottomRow,_row+1)
            CASE 7
                RingBell()
            OTHERWISE
                PutCharacter(character)
            END SWITCH
        NEXT
        Revision++
    END METHOD

    PUBLIC METHOD WriteGlyphBytes(bytes AS BYTE[]) AS VOID
        _lastWasCr := FALSE
        FOREACH character AS BYTE IN bytes
            PutCharacter(character)
        NEXT
        IF bytes:Length > 0
            Revision++
        ENDIF
    END METHOD

    INTERNAL METHOD WriteRawConsole(bytes AS BYTE[]) AS VOID
        _lastWasCr := FALSE
        FOREACH character AS BYTE IN bytes
            SWITCH (INT)character
            CASE 7
                RingBell()
            CASE 8
                _column := Math.Max(0,_column-1)
            CASE 9
                AdvanceTab()
            CASE 10
                AdvanceRow()
            CASE 13
                _column := 0
            CASE 255
                NOP
            OTHERWISE
                PutCharacter(character,FALSE)
            END SWITCH
        NEXT
        IF bytes:Length > 0
            Revision++
        ENDIF
    END METHOD

    PRIVATE METHOD PutCharacter(character AS BYTE, trackLogical := TRUE AS LOGIC) AS VOID
        IF _column == Width
            IF _row > BottomRow
                RETURN
            ENDIF
            IF trackLogical
                CurrentPage:Terminators[_row-1] := BasicLineTerminator.Wrap
            ENDIF
            _column := 0
            AdvanceRow()
        ENDIF
        VAR index := (_row-1)*Width+_column
        CurrentPage:WriteCell(index,character,AttributeByte)
        _column++
        IF trackLogical
            CurrentPage:Lengths[_row-1] := Math.Max(CurrentPage:Lengths[_row-1],_column)
        ENDIF
    END METHOD

    PRIVATE METHOD ErasePreviousCharacter() AS VOID
        IF _column > 0
            _column--
        ELSEIF _row > TopRow .AND. CurrentPage:Terminators[_row-2] == BasicLineTerminator.Wrap
            _row--
            _column := Width-1
        ELSE
            RETURN
        ENDIF
        VAR index := (_row-1)*Width+_column
        CurrentPage:WriteCell(index,(BYTE)32,AttributeByte)
        IF _column+1 == CurrentPage:Lengths[_row-1]
            CurrentPage:Lengths[_row-1] := _column
            IF CurrentPage:Terminators[_row-1] == BasicLineTerminator.Wrap .AND. CurrentPage:Lengths[_row] == 0
                CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD AdvanceTab() AS VOID
        VAR target := (_column/8+1)*8
        IF target < Width
            _column := target
        ELSEIF _row < BottomRow
            _row++
            _column := 0
        ENDIF
    END METHOD

    PUBLIC METHOD RingBell() AS VOID
        BellHandler?:Invoke()
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _lastWasCr := FALSE
        CurrentPage:Terminators[_row-1] := BasicLineTerminator.EndOfLine
        _column := 0
        AdvanceRow()
        Revision++
    END METHOD

    PRIVATE METHOD AdvanceRow() AS VOID
        IF _row == BottomRow
            ScrollRowsUp(TopRow,BottomRow,1)
        ELSE
            _row := Math.Min(25,_row+1)
        ENDIF
    END METHOD

    PRIVATE METHOD BlankRows(first AS INT, last AS INT) AS VOID
        CurrentPage:BlankRows(first,last,AttributeByte)
    END METHOD

    PRIVATE METHOD ScrollRowsUp(first AS INT, last AS INT, count AS INT) AS VOID
        VAR movable := last-first+1-count
        IF movable > 0
            CopyRows(first+count,first,movable)
        ENDIF
        BlankRows(last-count+1,last)
    END METHOD

    PRIVATE METHOD CopyRows(source AS INT, destination AS INT, count AS INT) AS VOID
        CurrentPage:CopyRows(source,destination,count)
    END METHOD

    PUBLIC METHOD Clear(mode AS INT) AS VOID
        IF mode < 0 .OR. mode > 2
            THROW BasicRuntimeException{5}
        ENDIF
        IF mode == 1 .AND. !_mode:IsGraphics
            RETURN
        ENDIF
        VAR redrawKeys := mode == 0
        IF mode == 1
            Graphics:ClearViewport()
            VAR viewport := Graphics:Viewport
            IF viewport:Width == _mode:PixelWidth
                VAR first := (viewport:Top+_mode:CellHeight-1)/_mode:CellHeight+1
                VAR last := (viewport:Bottom+1)/_mode:CellHeight
                IF first <= last
                    CurrentPage:ResetLogicalRows(first,last)
                ENDIF
            ENDIF
            redrawKeys := viewport:Bottom >= 24*_mode:CellHeight
        ELSE
            BlankRows(IIF(mode == 0,1,TopRow),IIF(mode == 0,25,BottomRow))
            Graphics:ResetDrawing()
        ENDIF
        IF mode == 2 .AND. TopRow > 1
            CurrentPage:Terminators[TopRow-2] := BasicLineTerminator.EndOfLine
        ENDIF
        _lastWasCr := FALSE
        _row := TopRow
        _column := 0
        IF redrawKeys .AND. KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        IF columns != 40 .AND. columns != 80
            THROW BasicRuntimeException{5}
        ENDIF
        IF columns == Width
            RETURN
        ENDIF
        VAR screenMode := _mode:ScreenMode
        SWITCH screenMode
        CASE 1
        CASE 2
            screenMode := IIF(columns == 40,1,2)
        CASE 7
        CASE 8
        CASE 9
            screenMode := IIF(columns == 40,7,8)
        CASE 10
            THROW BasicRuntimeException{5}
        END SWITCH
        VAR selected := _mode:Profile:GetMode(screenMode,columns,_codePage)
        Border := 0
        ChangeGeometry(selected,_colorburst,0,0)
    END METHOD

    PRIVATE METHOD ChangeGeometry(selected AS BasicDisplayMode, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        // Clear the old active page using its old addressing. The remaining
        // physical video memory is reinterpreted in the new mode.
        _memory:ClearPage(ActivePage,AttributeByte)
        IF selected:ScreenMode != _mode:ScreenMode
            Foreground := IIF(selected:IsGraphics,selected:AttributeCount-1,7)
            Background := 0
            Border := 0
            CursorVisible := FALSE
            CursorStart := selected:CellHeight-2
            CursorEnd := selected:CellHeight-1
            _palette := BasicPaletteState{selected,colorburst}
        ENDIF
        _mode := selected
        _colorburst := colorburst
        Graphics:ResetMode()
        TopRow := 1
        BottomRow := 24
        _lastWasCr := FALSE
        ResetPages(active,visible,FALSE)
        Revision++
    END METHOD

    PRIVATE METHOD ResetPages(active AS INT, visible AS INT, initializeAll AS LOGIC, preserveMemory := FALSE AS LOGIC, redrawKeys := TRUE AS LOGIC) AS VOID
        _memory:SelectMode(_mode)
        _pages := BasicVideoPage[]{_mode:PageCount}
        FOR VAR index := 0 UPTO _pages:Length-1
            _pages[index] := BasicVideoPage{_memory,_mode,index,AttributeByte,!preserveMemory .AND. (initializeAll .OR. index == active)}
            _pages[index]:Row := TopRow
        NEXT
        ActivePage := active
        VisiblePage := visible
        Ports:ResetMode(visible,_colorburst)
        _row := TopRow
        _column := 0
        _keyLabelBank := 0
        IF redrawKeys .AND. KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
        RefreshBiosMode()
        FOR VAR pageNumber := 0 UPTO 7
            RefreshBiosCursor(pageNumber)
        NEXT
    END METHOD

    PUBLIC PROPERTY Colorburst AS INT
        GET
            RETURN _colorburst
        END GET
    END PROPERTY

    PUBLIC METHOD SelectScreen(mode AS INT, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        IF colorburst < 0 .OR. colorburst > 255
            THROW BasicRuntimeException{5}
        ENDIF
        VAR selected := _mode:Profile:GetMode(mode,Width,_codePage)
        VAR changingMode := mode != _mode:ScreenMode
        IF active == Int32.MinValue
            active := IIF(changingMode,0,ActivePage)
        ENDIF
        IF visible == Int32.MinValue
            visible := IIF(changingMode,0,VisiblePage)
        ENDIF
        IF active < 0 .OR. active >= selected:PageCount .OR. visible < 0 .OR. visible >= selected:PageCount
            THROW BasicRuntimeException{5}
        ENDIF
        IF changingMode
            ChangeGeometry(selected,colorburst,active,visible)
            RETURN
        ENDIF
        VAR changingColorburst := (_colorburst == 0) != (colorburst == 0)
        IF changingColorburst
            Clear(0)
            _pages[active] := BasicVideoPage{_memory,_mode,active,AttributeByte}
            _pages[active]:Row := TopRow
            RefreshBiosCursor(active)
            _palette:SetColorburst(colorburst)
            _memory:Controller?:Reset(_mode)
            Ports:ResetMode(visible,colorburst)
            IF _mode:IsGraphics
                Background := _palette:BackgroundColorNumber
                Graphics:ResetMode()
            ENDIF
        ENDIF
        ActivePage := active
        VisiblePage := visible
        Ports:SelectPage(visible)
        _colorburst := colorburst
        IF changingColorburst
            RefreshBiosMode()
        ELSE
            RefreshBiosPage()
        ENDIF
        _lastWasCr := FALSE
        IF KeyDisplayVisible
            DrawKeyLabels()
        ENDIF
        Revision++
    END METHOD

    PRIVATE METHOD ValidatePage(pageNumber AS INT) AS VOID
        IF pageNumber < 0 .OR. pageNumber >= PageCount
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD CopyPage(source AS INT, destination AS INT) AS VOID
        ValidatePage(source)
        ValidatePage(destination)
        _pages[destination]:CopyContents(_pages[source])
        Revision++
    END METHOD

    PUBLIC METHOD VisibleScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF row < 1 .OR. row > 25 .OR. column < 1 .OR. column > Width
            THROW BasicRuntimeException{5}
        ENDIF
        VAR index := (row-1)*Width+column-1
        LOCAL character AS BYTE
        LOCAL colorAttribute AS BYTE
        IF _mode:IsGraphics
            IF attribute
                RETURN 0
            ENDIF
            _memory:ReadGraphicCell(Ports:DisplayByteOffset,Ports:PixelPan,index,OUT character,OUT colorAttribute)
            RETURN character
        ENDIF
        _memory:ReadDisplayCell(Ports:DisplayByteOffset,index,OUT character,OUT colorAttribute)
        RETURN IIF(attribute,(INT)colorAttribute,(INT)character)
    END METHOD

    PUBLIC METHOD Locate(row AS INT, column AS INT, visible AS INT, cursorStart AS INT, cursorEnd AS INT) AS VOID
        IF !IsAccessibleRow(row) .OR. column < 1 .OR. column > Width .OR. visible < 0 .OR. visible > 1 .OR. cursorStart < 0 .OR. cursorStart > 31 .OR. cursorEnd < 0 .OR. cursorEnd > 31
            THROW BasicRuntimeException{5}
        ENDIF
        _row := row
        _column := column-1
        IF !_mode:IsGraphics
            CursorVisible := visible != 0
            SELF:CursorStart := cursorStart
            SELF:CursorEnd := cursorEnd
            Ports:BasicCursorChanged(TRUE)
            RefreshBiosCursorShape()
        ENDIF
        _lastWasCr := FALSE
        Revision++
    END METHOD

    PUBLIC METHOD SetColor(fore AS INT, back AS INT, borderColor AS INT) AS VOID
        SWITCH _mode:ScreenMode
        CASE 0
            VAR borderSpecified := borderColor != Int32.MinValue
            fore := IIF(fore == Int32.MinValue,Foreground,fore)
            back := IIF(back == Int32.MinValue,Background,back)
            borderColor := IIF(borderColor == Int32.MinValue,Border,borderColor)
            IF fore < 0 .OR. fore > 31 .OR. back < 0 .OR. back > 15 .OR. borderColor < 0 .OR. borderColor > 15
                THROW BasicRuntimeException{5}
            ENDIF
            Foreground := fore
            Background := back%8
            Border := borderColor
            IF borderSpecified
                Ports:BasicBorderChanged()
                RefreshBiosColor()
            ENDIF
        CASE 1
            _palette:SetCgaColor(fore,back,borderColor)
            Background := _palette:BackgroundColorNumber
            RefreshBiosColor()
        CASE 2
            THROW BasicRuntimeException{5}
        OTHERWISE
            IF fore != Int32.MinValue .AND. (fore < 1 .OR. fore >= _mode:AttributeCount)
                THROW BasicRuntimeException{5}
            ENDIF
            IF borderColor != Int32.MinValue .AND. (borderColor < 0 .OR. borderColor > 255)
                THROW BasicRuntimeException{5}
            ENDIF
            IF back != Int32.MinValue
                _palette:SetGraphicsBackground(back)
                Background := _palette:BackgroundColorNumber
            ENDIF
            IF fore != Int32.MinValue
                Foreground := fore
                Graphics:SetDrawingColor(fore)
            ENDIF
        END SWITCH
        Revision++
    END METHOD

    PUBLIC METHOD ResetPalette() AS VOID
        _palette:ResetProgrammable()
        Ports:BasicPaletteChanged()
        IF _mode:IsGraphics
            Background := _palette:BackgroundColorNumber
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD AssignPalette(attribute AS INT, colorNumber AS INT) AS VOID
        _palette:Assign(attribute,colorNumber)
        Ports:BasicPaletteChanged()
        IF _mode:IsGraphics
            Background := _palette:BackgroundColorNumber
        ENDIF
        Revision++
    END METHOD

    PUBLIC PROPERTY PaletteEntryCount AS INT => _palette:EntryCount

    PUBLIC METHOD AssignPalette(colors AS INT[]) AS VOID
        _palette:AssignAll(colors)
        Ports:BasicPaletteChanged()
        IF _mode:IsGraphics
            Background := _palette:BackgroundColorNumber
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD MarkChanged() AS VOID
        Revision++
    END METHOD

    PUBLIC METHOD ReadActivePixel(x AS INT, y AS INT) AS BYTE
        RETURN CurrentPage:ReadPixel(x,y)
    END METHOD

    PUBLIC METHOD WriteActivePixel(x AS INT, y AS INT, attribute AS BYTE) AS VOID
        CurrentPage:WritePixel(x,y,attribute)
    END METHOD

    PUBLIC METHOD FillActiveSpan(y AS INT, first AS INT, count AS INT, attribute AS BYTE) AS VOID
        CurrentPage:FillSpan(y,first,count,attribute)
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        IF first < 1 .OR. last > 24 .OR. first > last
            THROW BasicRuntimeException{5}
        ENDIF
        TopRow := first
        BottomRow := last
        _row := first
        _column := 0
        _lastWasCr := FALSE
        Revision++
    END METHOD

    PUBLIC METHOD SetEditorActive(active AS LOGIC) AS VOID
        IF _editorActive != active
            _editorActive := active
            _insertMode := FALSE
            Revision++
        ENDIF
    END METHOD

    PUBLIC METHOD CaptureSnapshot() AS BasicTextSnapshot
        IF _mode:IsGraphics
            THROW InvalidOperationException{"Use CaptureDisplaySnapshot for graphics modes."}
        ENDIF
        RETURN (BasicTextSnapshot)CaptureDisplaySnapshot()
    END METHOD

    PUBLIC METHOD CaptureDisplaySnapshot() AS BasicDisplaySnapshot
        VAR shown := _pages[VisiblePage]
        VAR palette := _palette:Colors(TRUE,Ports:PlaneMask,Ports:DisplayEnabled)
        VAR cursorShown := CursorVisible .OR. _editorActive
        VAR row := shown:Row-1
        VAR column := Math.Min(shown:Column,Width-1)
        IF _mode:IsGraphics
            VAR alternatePalette := _palette:Colors(!Ports:BlinkEnabled,Ports:PlaneMask,Ports:DisplayEnabled)
            VAR borderColor := Ports:BorderColor(IIF(_mode:ScreenMode == 1,palette[0],BasicVideoPalette.Ega[0]))
            // GW-BASIC 3.23 draws a steady software input cursor in graphics
            // modes. LOCATE's hardware cursor attributes apply to text only.
            VAR graphicsCursor := _editorActive .AND. ActivePage == VisiblePage
            RETURN BasicIndexedSnapshot{Revision,_mode,ActivePage,VisiblePage,_memory:CaptureDisplayPixels(Ports:DisplayByteOffset,Ports:PixelPan),palette,alternatePalette,0,borderColor,row,column,graphicsCursor,0,_mode:CellHeight-1,Foreground,FALSE}
        ENDIF
        VAR firstScanline := IIF(_editorActive .AND. _insertMode,_mode:CellHeight/2,CursorStart)
        VAR lastScanline := IIF(_editorActive .AND. _insertMode,_mode:CellHeight-1,CursorEnd)
        VAR textBorder := IIF(_mode:Profile:IsMonochrome,0,Border)
        VAR cursorAddress := IIF(Ports:CursorAddressOverride,Ports:CursorAddress,BasicVisibleCursorAddress())
        VAR addressMask := IIF(_mode:Profile:IsEga,_memory:PlaneLength-1,_mode:Profile:VideoMemory/2-1)
        VAR relativeCursor := (cursorAddress-Ports:StartAddress) & addressMask
        row := relativeCursor/Width
        column := relativeCursor%Width
        IF Ports:CursorShapeOverride
            firstScanline := Ports:CursorStart
            lastScanline := Ports:CursorEnd
            cursorShown := Ports:CursorEnabled
        ENDIF
        cursorShown := cursorShown .AND. row < _mode:Rows
        _memory:CaptureDisplayText(Ports:DisplayByteOffset,OUT VAR characters,OUT VAR attributes)
        VAR font := _memory:CaptureFont()
        RETURN BasicTextSnapshot{Revision,_mode,ActivePage,VisiblePage,characters,attributes,row,column,cursorShown,firstScanline,lastScanline,palette,textBorder,Ports:BorderColor(palette[textBorder]),font,_memory:AlternateFont,Ports:BlinkEnabled}
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN ReadPageValue(ActivePage,row,column,attribute)
    END METHOD

    PUBLIC METHOD QueryScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF !IsAccessibleRow(row)
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN ScreenValue(row,column,attribute)
    END METHOD

    PRIVATE METHOD IsAccessibleRow(row AS INT) AS LOGIC
        // Row 25 is available for status output with KEY OFF, but never scrolls.
        RETURN (row >= TopRow .AND. row <= BottomRow) .OR. (row == 25 .AND. !KeyDisplayVisible .AND. TopRow == 1 .AND. BottomRow == 24)
    END METHOD

    PRIVATE METHOD ReadPageValue(pageNumber AS INT, row AS INT, column AS INT, attribute AS LOGIC) AS INT
        IF row < 1 .OR. row > 25 .OR. column < 1 .OR. column > Width
            THROW BasicRuntimeException{5}
        ENDIF
        VAR index := (row-1)*Width+column-1
        IF attribute .AND. _mode:IsGraphics
            RETURN 0
        ENDIF
        _pages[pageNumber]:ReadCell(index,OUT VAR character,OUT VAR colorAttribute)
        RETURN IIF(attribute,(INT)colorAttribute,(INT)character)
    END METHOD
END CLASS
