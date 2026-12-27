USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

// Store hardware color numbers separately from the attributes in video memory.
INTERNAL SEALED CLASS BasicPaletteState
    PRIVATE INITONLY _mode AS BasicDisplayMode
    PRIVATE _mapping AS INT[]
    PRIVATE INITONLY _hardwareColors := INT[]{16} AS INT[]
    PRIVATE _colorburst AS INT
    PRIVATE _cgaColorRegister := 0x30 AS INT

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode, colorburst AS INT)
        _mode := mode
        _colorburst := colorburst
        Reset()
    END CONSTRUCTOR

    PUBLIC PROPERTY BackgroundColorNumber AS INT => _mapping[0]
    PUBLIC PROPERTY CgaColorRegister AS INT => _cgaColorRegister
    PUBLIC PROPERTY EntryCount AS INT
        GET
            RequireEga()
            RETURN _mapping:Length
        END GET
    END PROPERTY

    PUBLIC METHOD Reset() AS VOID
        Array.Fill(_hardwareColors,-1)
        // IBM BIOS initializes the high-resolution CGA color select to 3Fh.
        _cgaColorRegister := IIF(_mode:ScreenMode == 2,0x3F,0x30)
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
            attribute := attribute%_mapping:Length
            _mapping[attribute] := colorNumber
            ClearHardwareColor(attribute)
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
                ClearHardwareColor(index)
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
            _cgaColorRegister := (_cgaColorRegister & 0x30) | _mapping[0]
            ClearHardwareColor(0)
        ENDIF
        IF overrideSelection != Int32.MinValue
            selection := overrideSelection
        ENDIF
        IF selection != Int32.MinValue
            VAR highIntensity := IIF(_mode:Profile:Adapter == BasicVideoAdapter.Cga,8,0)
            _cgaColorRegister := (_cgaColorRegister & 15) | IIF(highIntensity != 0,16,0) | (selection%2)*32
            VAR colors := IIF(selection%2 == 0,<INT>{2,4,6},IIF(_colorburst == 0,<INT>{3,5,7},<INT>{3,4,7}))
            FOR VAR index := 0 UPTO 2
                _mapping[index+1] := colors[index]+highIntensity
                ClearHardwareColor(index+1)
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD SetGraphicsBackground(colorNumber AS INT) AS VOID
        IF colorNumber < 0 .OR. colorNumber >= _mode:ColorCount
            THROW BasicRuntimeException{5}
        ENDIF
        _mapping[0] := IIF(_mode:ScreenMode == 7 .OR. _mode:ScreenMode == 8,colorNumber%8,colorNumber)
        ClearHardwareColor(0)
    END METHOD

    PUBLIC METHOD SetCgaPortColor(value AS INT) AS VOID
        _cgaColorRegister := value & 63
        SWITCH _mode:ScreenMode
        CASE 1
            _mapping[0] := value & 15
            VAR selected := (value & 32) != 0
            VAR intensity := IIF((value & 16) != 0,8,0)
            VAR colors := IIF(!selected,<INT>{2,4,6},IIF(_colorburst == 0,<INT>{3,5,7},<INT>{3,4,7}))
            FOR VAR index := 0 UPTO 2
                _mapping[index+1] := colors[index]+intensity
            NEXT
        CASE 2
            _mapping[1] := value & 15
        END SWITCH
    END METHOD

    PUBLIC METHOD SetCgaPortColorburst(colorburst AS INT) AS VOID
        _colorburst := colorburst
        SetCgaPortColor(_cgaColorRegister)
    END METHOD

    PUBLIC METHOD SetHardwareColor(attribute AS INT, value AS INT) AS VOID
        RequireEga()
        _hardwareColors[attribute & 15] := value & 63
    END METHOD

    PRIVATE METHOD ClearHardwareColor(attribute AS INT) AS VOID
        _hardwareColors[HardwareIndex(attribute,TRUE)] := -1
        _hardwareColors[HardwareIndex(attribute,FALSE)] := -1
    END METHOD

    PRIVATE METHOD HardwareIndex(attribute AS INT, blinkVisible AS LOGIC) AS INT
        IF _mode:ScreenMode == 10
            VAR index := IIF((attribute & 1) != 0,3,0) | IIF((attribute & 2) != 0,12,0)
            RETURN IIF(blinkVisible,index,index & 7)
        ENDIF
        IF _mode:ScreenMode == 9 .AND. _mode:AttributeCount == 4
            RETURN (attribute & 1) | ((attribute & 2) << 1)
        ENDIF
        RETURN attribute
    END METHOD

    PRIVATE METHOD EnabledAttribute(attribute AS INT, planeMask AS INT) AS INT
        IF _mode:ScreenMode == 10 .OR. (_mode:ScreenMode == 9 .AND. _mode:AttributeCount == 4)
            VAR mask := IIF((planeMask & 1) != 0,1,0) | IIF((planeMask & 4) != 0,2,0)
            RETURN attribute & mask
        ENDIF
        RETURN attribute & planeMask
    END METHOD

    PUBLIC METHOD Colors(blinkVisible AS LOGIC, planeMask := 15 AS INT, displayEnabled := TRUE AS LOGIC) AS ImmutableArray<INT>
        VAR colors := INT[]{_mapping:Length}
        FOR VAR index := 0 UPTO colors:Length-1
            IF !displayEnabled
                colors[index] := BasicVideoPalette.Ega[0]
                LOOP
            ENDIF
            VAR attribute := EnabledAttribute(index,planeMask)
            VAR hardwareColor := _hardwareColors[HardwareIndex(attribute,blinkVisible)]
            IF hardwareColor >= 0
                IF _mode:Profile:IsMonochrome
                    colors[index] := BasicVideoPalette.MonoLevel(IIF((hardwareColor & 8) == 0,0,IIF((hardwareColor & 16) == 0,1,2)))
                ELSE
                    colors[index] := BasicVideoPalette.EgaColor(hardwareColor)
                ENDIF
                LOOP
            ENDIF
            VAR colorNumber := _mapping[attribute]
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
