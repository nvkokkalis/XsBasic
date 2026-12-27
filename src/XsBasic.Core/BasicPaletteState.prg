USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

// Store hardware color numbers separately from the attributes in video memory.
INTERNAL SEALED CLASS BasicPaletteState
    PRIVATE INITONLY _mode AS BasicDisplayMode
    PRIVATE _mapping AS INT[]
    PRIVATE _colorburst AS INT

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode, colorburst AS INT)
        _mode := mode
        _colorburst := colorburst
        Reset()
    END CONSTRUCTOR

    PUBLIC PROPERTY BackgroundColorNumber AS INT => _mapping[0]
    PUBLIC PROPERTY EntryCount AS INT
        GET
            RequireEga()
            RETURN _mapping:Length
        END GET
    END PROPERTY

    PUBLIC METHOD Reset() AS VOID
        SWITCH _mode:ScreenMode
        CASE 1
            _mapping := IIF(_colorburst == 0,<INT>{0,11,13,15},<INT>{0,11,12,15})
        CASE 2
            _mapping := <INT>{0,15}
        CASE 9
            _mapping := IIF(_mode:AttributeCount == 4,<INT>{0,11,12,15},<INT>{0,1,2,3,4,5,20,7,56,57,58,59,60,61,62,63})
        CASE 10
            // SCREEN 10 uses the nine combinations of off, normal and high
            // intensity during the two hardware blink phases.
            _mapping := <INT>{0,4,3,8}
        OTHERWISE
            IF _mode:Profile:IsMonochrome
                _mapping := <INT>{0,1,1,1,1,1,1,1,0,2,2,2,2,2,2,2}
            ELSE
                _mapping := <INT>{0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15}
            ENDIF
        END SWITCH
    END METHOD

    PUBLIC METHOD SetColorburst(colorburst AS INT) AS VOID
        _colorburst := colorburst
        Reset()
    END METHOD

    PUBLIC METHOD Assign(attribute AS INT, colorNumber AS INT) AS VOID
        RequireEga()
        VAR attributeLimit := IIF(_mode:ScreenMode == 0 .AND. !_mode:Profile:IsMonochrome,32,_mapping:Length)
        IF attribute < 0 .OR. attribute >= attributeLimit .OR. colorNumber < -1 .OR. colorNumber >= _mode:ColorCount
            THROW BasicRuntimeException{5}
        ENDIF
        IF colorNumber != -1
            _mapping[attribute%_mapping:Length] := colorNumber
        ENDIF
    END METHOD

    PUBLIC METHOD AssignAll(colors AS INT[]) AS VOID
        IF colors:Length != EntryCount
            THROW BasicRuntimeException{5}
        ENDIF
        FOREACH colorNumber AS INT IN colors
            IF colorNumber < -1 .OR. colorNumber >= _mode:ColorCount
                THROW BasicRuntimeException{5}
            ENDIF
        NEXT
        FOR VAR index := 0 UPTO colors:Length-1
            IF colors[index] != -1
                _mapping[index] := colors[index]
            ENDIF
        NEXT
    END METHOD

    PUBLIC METHOD ResetProgrammable() AS VOID
        RequireEga()
        Reset()
    END METHOD

    PRIVATE METHOD RequireEga() AS VOID
        IF _mode:Profile:Adapter != BasicVideoAdapter.EgaColor .AND. _mode:Profile:Adapter != BasicVideoAdapter.EgaMonochrome
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD SetCgaColor(background AS INT, selection AS INT, overrideSelection AS INT) AS VOID
        // The COLOR arguments are bytes in SCREEN 1. Omitted entries arrive
        // as a sentinel outside the BASIC integer range.
        FOREACH value AS INT IN <INT>{background,selection,overrideSelection}
            IF value != Int32.MinValue .AND. (value < 0 .OR. value > 255)
                THROW BasicRuntimeException{5}
            ENDIF
        NEXT
        IF background != Int32.MinValue
            _mapping[0] := background%16
        ENDIF
        IF overrideSelection != Int32.MinValue
            selection := overrideSelection
        ENDIF
        IF selection != Int32.MinValue
            VAR highIntensity := IIF(_mode:Profile:Adapter == BasicVideoAdapter.Cga,8,0)
            VAR colors := IIF(selection%2 == 0,<INT>{2,4,6},IIF(_colorburst == 0,<INT>{3,5,7},<INT>{3,4,7}))
            FOR VAR index := 0 UPTO 2
                _mapping[index+1] := colors[index]+highIntensity
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD SetGraphicsBackground(colorNumber AS INT) AS VOID
        IF colorNumber < 0 .OR. colorNumber >= _mode:ColorCount
            THROW BasicRuntimeException{5}
        ENDIF
        _mapping[0] := IIF(_mode:ScreenMode == 7 .OR. _mode:ScreenMode == 8,colorNumber%8,colorNumber)
    END METHOD

    PUBLIC METHOD Colors(blinkVisible AS LOGIC) AS ImmutableArray<INT>
        VAR colors := INT[]{_mapping:Length}
        FOR VAR index := 0 UPTO colors:Length-1
            VAR colorNumber := _mapping[index]
            SWITCH _mode:ScreenMode
            CASE 9
                colors[index] := IIF(_mode:ColorCount == 16,BasicVideoPalette.Ega[colorNumber],BasicVideoPalette.EgaColor(colorNumber))
            CASE 10
                colors[index] := BasicVideoPalette.MonoLevel(IIF(blinkVisible,colorNumber/3,colorNumber%3))
            OTHERWISE
                colors[index] := IIF(_mode:Profile:IsMonochrome,BasicVideoPalette.MonoLevel(colorNumber),BasicVideoPalette.Ega[colorNumber])
            END SWITCH
        NEXT
        RETURN ImmutableArray.CreateRange<INT>(colors)
    END METHOD
END CLASS
