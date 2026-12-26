USING System
USING System.Globalization
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    PUBLIC METHOD SetKeyDisplay(visible AS LOGIC) AS VOID
        IF visible != KeyDisplayVisible
            KeyDisplayVisible := visible
            IF visible .AND. _row == 25
                _row := BottomRow
                _column := 0
            ENDIF
            RefreshKeyLabels()
        ENDIF
    END METHOD

    PUBLIC METHOD RefreshKeyLabels() AS VOID
        IF KeyDisplayVisible
            DrawKeyLabels()
        ELSE
            BlankRows(25,25)
        ENDIF
        Revision++
    END METHOD

    PUBLIC METHOD AdvanceKeyLabels() AS VOID
        IF KeyDisplayVisible .AND. Width == 40
            _keyLabelBank := 1-_keyLabelBank
            RefreshKeyLabels()
        ENDIF
    END METHOD

    // KEYDSP writes fixed-width labels directly on the last row, with the
    // macro preview in reverse video. It leaves the program cursor alone.
    PRIVATE METHOD DrawKeyLabels() AS VOID
        BlankRows(25,25)
        VAR count := Width/8
        VAR first := 1+IIF(Width == 40,_keyLabelBank*5,0)
        VAR reverseAttribute := (BYTE)IIF(_mode:IsGraphics,Foreground*16,(Foreground%8)*16+Background)
        FOR VAR index := 0 UPTO count-1
            VAR number := first+index
            VAR digits := BasicText.Encode(number:ToString(CultureInfo.InvariantCulture))
            VAR start := 24*Width+index*8
            FOR VAR digitIndex := 0 UPTO digits:Length-1
                CurrentPage:WriteCell(start+digitIndex,digits[digitIndex],AttributeByte)
            NEXT
            VAR definition := _functionKeys:GetDefinition(number)
            VAR preview := 7-digits:Length
            FOR VAR characterIndex := 0 UPTO preview-1
                VAR cell := start+digits:Length+characterIndex
                CurrentPage:WriteCell(cell,IIF(characterIndex < definition:Length,BasicFunctionKeys.LabelGlyph(definition[characterIndex]),(BYTE)32),reverseAttribute)
            NEXT
        NEXT
        CurrentPage:Lengths[24] := Width
    END METHOD
END CLASS
