USING System
USING System.Threading
NAMESPACE XsBasic.Core

// BIOS functions operate on hardware pages and physical coordinates. They
// share the adapter storage while remaining independent of BASIC VIEW PRINT.
INTERNAL SEALED PARTIAL CLASS BasicVideoState
    INTERNAL METHOD BiosSelectMode(modeValue AS INT) AS VOID
        VAR biosMode := modeValue & 0x7F
        VAR profile := _mode:Profile
        LOCAL screenMode := 0 AS INT
        LOCAL columns := 80 AS INT
        LOCAL colorburst := 0 AS INT
        SWITCH biosMode
        CASE 0
        CASE 1
            columns := 40
            colorburst := IIF(biosMode == 0,1,0)
        CASE 2
        CASE 3
            colorburst := IIF(biosMode == 2,1,0)
        CASE 4
        CASE 5
            screenMode := 1
            colorburst := IIF(biosMode == 5,1,0)
        CASE 6
            screenMode := 2
        CASE 7
            IF !profile:IsMonochrome
                THROW BasicRuntimeException{5}
            ENDIF
        CASE 0x0D
            screenMode := 7
        CASE 0x0E
            screenMode := 8
        CASE 0x0F
            screenMode := 10
        CASE 0x10
            screenMode := 9
        OTHERWISE
            THROW BasicRuntimeException{5}
        END SWITCH
        IF profile:IsMonochrome .AND. biosMode < 7
            THROW BasicRuntimeException{5}
        ENDIF
        VAR selected := profile:GetMode(screenMode,columns,_codePage)
        VAR preserve := profile:IsEga .AND. (modeValue & 128) != 0
        _mode := selected
        _colorburst := colorburst
        Foreground := IIF(selected:IsGraphics,selected:AttributeCount-1,7)
        Background := 0
        Border := 0
        CursorVisible := !selected:IsGraphics
        CursorStart := selected:CellHeight-2
        CursorEnd := selected:CellHeight-1
        _palette := BasicPaletteState{selected,colorburst}
        Graphics:ResetMode()
        TopRow := 1
        BottomRow := 24
        _lastWasCr := FALSE
        ResetPages(0,0,!preserve,preserve,FALSE)
        IF profile:Adapter == BasicVideoAdapter.Cga .AND. (biosMode == 0 .OR. biosMode == 2)
            Ports:Write(Ports:CrtcBase+4,(BYTE)IIF(biosMode == 0,0x2C,0x2D))
        ENDIF
        _biosVideo[0x49] := (BYTE)biosMode
        _biosVideo[0x65] := Ports:ModeControl
        IF preserve
            _biosVideo[0x87] := (BYTE)(_biosVideo[0x87] | 128)
        ENDIF
        Revision++
    END METHOD

    INTERNAL METHOD BiosSelectPage(pageNumber AS INT) AS VOID
        ValidatePage(pageNumber)
        ActivePage := pageNumber
        VisiblePage := pageNumber
        Ports:SelectPage(pageNumber)
        RefreshBiosPage()
        _lastWasCr := FALSE
        Revision++
    END METHOD

    INTERNAL METHOD BiosCursorShape(firstScan AS INT, lastScan AS INT) AS VOID
        CursorStart := firstScan & 31
        CursorEnd := lastScan & 31
        CursorVisible := (firstScan & 32) == 0
        Ports:BasicCursorChanged(TRUE)
        RefreshBiosCursorShape()
        Revision++
    END METHOD

    INTERNAL METHOD BiosSetCursor(pageNumber AS INT, rowNumber AS INT, columnNumber AS INT) AS VOID
        ValidatePage(pageNumber)
        IF rowNumber < 0 .OR. rowNumber >= _mode:Rows .OR. columnNumber < 0 .OR. columnNumber >= Width
            THROW BasicRuntimeException{5}
        ENDIF
        _pages[pageNumber]:Row := rowNumber+1
        _pages[pageNumber]:Column := columnNumber
        IF pageNumber == VisiblePage
            Ports:BasicCursorChanged(FALSE)
        ENDIF
        RefreshBiosCursor(pageNumber)
        _lastWasCr := FALSE
        Revision++
    END METHOD

    INTERNAL METHOD BiosGetCursor(pageNumber AS INT, position OUT INT, shape OUT INT) AS VOID
        ValidatePage(pageNumber)
        position := BasicValueBytes.ReadWord(_biosVideo,0x50+pageNumber*2)
        shape := BasicValueBytes.ReadWord(_biosVideo,0x60)
    END METHOD

    INTERNAL METHOD BiosReadCharacter(pageNumber AS INT) AS INT
        ValidatePage(pageNumber)
        VAR screenPage := _pages[pageNumber]
        VAR index := (screenPage:Row-1)*Width+Math.Min(screenPage:Column,Width-1)
        screenPage:ReadCell(index,OUT VAR character,OUT VAR attribute)
        RETURN (INT)character | ((INT)attribute << 8)
    END METHOD

    INTERNAL METHOD BiosWriteCharacters(pageNumber AS INT, character AS BYTE, attribute AS BYTE, count AS INT, replaceAttribute AS LOGIC, cancellation AS CancellationToken) AS VOID
        ValidatePage(pageNumber)
        VAR screenPage := _pages[pageNumber]
        VAR start := (screenPage:Row-1)*Width+Math.Min(screenPage:Column,Width-1)
        VAR limit := Math.Min(count,_mode:Rows*Width-start)
        FOR VAR index := start UPTO start+limit-1
            cancellation.ThrowIfCancellationRequested()
            BiosWriteCell(screenPage,index,character,attribute,replaceAttribute)
        NEXT
        IF limit > 0
            Revision++
        ENDIF
    END METHOD

    PRIVATE METHOD BiosWriteCell(screenPage AS BasicVideoPage, index AS INT, character AS BYTE, attribute AS BYTE, replaceAttribute AS LOGIC) AS VOID
        IF !_mode:IsGraphics
            IF !replaceAttribute
                screenPage:ReadCell(index,OUT NULL,OUT attribute)
            ENDIF
            screenPage:WriteCell(index,character,attribute)
        ELSE
            VAR x := (index%Width)*_mode:CellWidth
            VAR y := (index/Width)*_mode:CellHeight
            VAR color := (BYTE)((INT)attribute & (_mode:AttributeCount-1))
            VAR xorPixels := (attribute & 128) != 0
            FOR VAR scanline := 0 UPTO _mode:CellHeight-1
                VAR glyph := _mode:Font:RowMask(character,scanline)
                FOR VAR column := 0 UPTO _mode:CellWidth-1
                    VAR setPixel := (glyph & (1 << (_mode:CellWidth-1-column))) != 0
                    IF xorPixels
                        IF setPixel
                            screenPage:WritePixel(x+column,y+scanline,(BYTE)(screenPage:ReadPixel(x+column,y+scanline) ~ color))
                        ENDIF
                    ELSE
                        screenPage:WritePixel(x+column,y+scanline,IIF(setPixel,color,(BYTE)0))
                    ENDIF
                NEXT
            NEXT
        ENDIF
        VAR rowIndex := index/Width
        screenPage:Lengths[rowIndex] := Math.Max(screenPage:Lengths[rowIndex],index%Width+1)
    END METHOD

    INTERNAL METHOD BiosReadPixel(pageNumber AS INT, x AS INT, y AS INT) AS BYTE
        ValidatePage(pageNumber)
        IF !_mode:IsGraphics .OR. x < 0 .OR. x >= _mode:PixelWidth .OR. y < 0 .OR. y >= _mode:PixelHeight
            RETURN 0
        ENDIF
        RETURN _pages[pageNumber]:ReadPixel(x,y)
    END METHOD

    INTERNAL METHOD BiosWritePixel(pageNumber AS INT, x AS INT, y AS INT, attribute AS BYTE) AS VOID
        ValidatePage(pageNumber)
        IF !_mode:IsGraphics .OR. x < 0 .OR. x >= _mode:PixelWidth .OR. y < 0 .OR. y >= _mode:PixelHeight
            RETURN
        ENDIF
        VAR screenPage := _pages[pageNumber]
        VAR color := (BYTE)((INT)attribute & (_mode:AttributeCount-1))
        IF (attribute & 128) != 0
            color := (BYTE)(color ~ screenPage:ReadPixel(x,y))
        ENDIF
        screenPage:WritePixel(x,y,color)
        Revision++
    END METHOD

    INTERNAL METHOD BiosScroll(pageNumber AS INT, firstRow AS INT, firstColumn AS INT, lastRow AS INT, lastColumn AS INT, lines AS INT, down AS LOGIC, attribute AS BYTE, cancellation AS CancellationToken) AS VOID
        ValidatePage(pageNumber)
        lastRow := Math.Min(lastRow,_mode:Rows-1)
        lastColumn := Math.Min(lastColumn,Width-1)
        IF firstRow > lastRow .OR. firstColumn > lastColumn
            RETURN
        ENDIF
        VAR height := lastRow-firstRow+1
        VAR distance := IIF(lines == 0,height,Math.Min(lines,height))
        VAR direction := IIF(down,-1,1)
        VAR destination := IIF(down,lastRow,firstRow)
        VAR screenPage := _pages[pageNumber]
        FOR VAR rowIndex := 1 UPTO height
            cancellation.ThrowIfCancellationRequested()
            VAR sourceRow := destination+distance*direction
            VAR copy := sourceRow >= firstRow .AND. sourceRow <= lastRow
            IF copy .AND. firstColumn == 0 .AND. lastColumn == Width-1
                screenPage:CopyRows(sourceRow+1,destination+1,1)
            ELSEIF !_mode:IsGraphics
                FOR VAR column := firstColumn UPTO lastColumn
                    LOCAL character := (BYTE)32 AS BYTE
                    LOCAL cellAttribute := attribute AS BYTE
                    IF copy
                        screenPage:ReadCell(sourceRow*Width+column,OUT character,OUT cellAttribute)
                    ENDIF
                    screenPage:WriteCell(destination*Width+column,character,cellAttribute)
                NEXT
            ELSE
                VAR firstPixel := firstColumn*_mode:CellWidth
                VAR pixelCount := (lastColumn-firstColumn+1)*_mode:CellWidth
                FOR VAR scanline := 0 UPTO _mode:CellHeight-1
                    VAR targetY := destination*_mode:CellHeight+scanline
                    IF copy
                        VAR sourceY := sourceRow*_mode:CellHeight+scanline
                        FOR VAR x := firstPixel UPTO firstPixel+pixelCount-1
                            screenPage:WritePixel(x,targetY,screenPage:ReadPixel(x,sourceY))
                        NEXT
                    ELSE
                        screenPage:FillSpan(targetY,firstPixel,pixelCount,(BYTE)((INT)attribute & (_mode:AttributeCount-1)))
                    ENDIF
                NEXT
            ENDIF
            destination += direction
        NEXT
        screenPage:ResetLogicalRows(firstRow+1,lastRow+1)
        Revision++
    END METHOD

    INTERNAL METHOD BiosTeletype(pageNumber AS INT, character AS BYTE, attribute AS BYTE, cancellation AS CancellationToken) AS VOID
        ValidatePage(pageNumber)
        VAR screenPage := _pages[pageNumber]
        VAR rowNumber := screenPage:Row-1
        VAR columnNumber := Math.Min(screenPage:Column,Width-1)
        SWITCH (INT)character
        CASE 7
            RingBell()
            RETURN
        CASE 8
            columnNumber := Math.Max(0,columnNumber-1)
        CASE 10
            rowNumber++
        CASE 13
            columnNumber := 0
        OTHERWISE
            BiosWriteCell(screenPage,rowNumber*Width+columnNumber,character,attribute,FALSE)
            columnNumber++
            IF columnNumber == Width
                columnNumber := 0
                rowNumber++
            ENDIF
        END SWITCH
        IF rowNumber >= _mode:Rows
            LOCAL blankAttribute := (BYTE)0 AS BYTE
            IF !_mode:IsGraphics
                screenPage:ReadCell((_mode:Rows-1)*Width,OUT NULL,OUT blankAttribute)
            ENDIF
            BiosScroll(pageNumber,0,0,_mode:Rows-1,Width-1,1,FALSE,blankAttribute,cancellation)
            rowNumber := _mode:Rows-1
        ENDIF
        BiosSetCursor(pageNumber,rowNumber,columnNumber)
    END METHOD

    INTERNAL METHOD BiosCgaPalette(selector AS INT, color AS INT) AS VOID
        IF _mode:Profile:IsMonochrome .OR. selector < 0 .OR. selector > 1
            THROW BasicRuntimeException{5}
        ENDIF
        IF _mode:ScreenMode == 0
            IF selector == 0
                Border := color & 15
                Ports:BasicBorderChanged()
            ENDIF
        ELSE
            VAR registerValue := _palette:CgaColorRegister
            IF selector == 0
                registerValue := (registerValue & 0x30) | (color & 15)
            ELSE
                registerValue := (registerValue & ~32) | ((color & 1) << 5)
            ENDIF
            ApplyCgaPortColor(registerValue)
        ENDIF
        RefreshBiosColor()
        Revision++
    END METHOD

    INTERNAL METHOD BiosEgaAttribute(index AS INT, attribute AS BYTE) AS VOID
        IF !_mode:Profile:IsEga
            THROW BasicRuntimeException{5}
        ENDIF
        Ports:BiosAttribute(index,attribute)
    END METHOD
END CLASS
