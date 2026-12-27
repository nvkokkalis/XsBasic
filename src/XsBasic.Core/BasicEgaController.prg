USING System
NAMESPACE XsBasic.Core

// IBM EGA sequencer and graphics controller. CPU reads load all four
// latches. CPU writes select planes and combine data with those latches.
INTERNAL SEALED CLASS BasicEgaController
    PRIVATE INITONLY _memory AS BasicVideoMemory
    PRIVATE INITONLY _sequencer := BYTE[]{5} AS BYTE[]
    PRIVATE INITONLY _graphics := BYTE[]{9} AS BYTE[]
    PRIVATE INITONLY _latches := BYTE[]{4} AS BYTE[]
    PRIVATE _sequencerIndex AS INT
    PRIVATE _graphicsIndex AS INT
    PUBLIC PROPERTY MiscOutput AS BYTE AUTO GET PRIVATE SET
    PUBLIC PROPERTY CrtcBase AS INT => IIF((MiscOutput & 1) != 0,0x3D4,0x3B4)
    PUBLIC PROPERTY DisplayEnabled AS LOGIC => (_sequencer[1] & 32) == 0

    PUBLIC CONSTRUCTOR(memory AS BasicVideoMemory)
        _memory := memory
    END CONSTRUCTOR

    PUBLIC METHOD Reset(mode AS BasicDisplayMode) AS VOID
        Array.Clear(_sequencer)
        Array.Clear(_graphics)
        Array.Clear(_latches)
        MiscOutput := (BYTE)IIF(mode:Profile:IsMonochrome,2,3)
        _sequencer[0] := 3
        _sequencer[2] := 15
        _sequencer[4] := (BYTE)IIF(mode:Profile:VideoMemory > 65536,6,4)
        _graphics[6] := 5 // graphics, A0000 64 KiB aperture
        _graphics[7] := 15
        _graphics[8] := 255
        SWITCH mode:ScreenMode
        CASE 0
            _sequencer[2] := 3
            _sequencer[4] := (BYTE)((_sequencer[4] & ~4) | 1)
            _graphics[5] := 0x10
            _graphics[6] := (BYTE)IIF(mode:Profile:IsMonochrome,0x0A,0x0E)
        CASE 1
            _sequencer[2] := 3
            _sequencer[4] := (BYTE)(_sequencer[4] & ~4)
            _graphics[5] := 0x30
            _graphics[6] := 0x0F
        CASE 2
            _sequencer[2] := 1
            _graphics[6] := 0x0D
        CASE 9
            IF mode:AttributeCount == 4
                _sequencer[4] := 0
                _graphics[5] := 0x10
                _graphics[6] := 7
            ENDIF
        END SWITCH
        _sequencerIndex := 2
        _graphicsIndex := 4
        UpdateFontMaps()
    END METHOD

    PUBLIC METHOD WritePort(port AS INT, value AS BYTE) AS LOGIC
        SWITCH port
        CASE 0x3C2
            MiscOutput := value
        CASE 0x3C4
            _sequencerIndex := value & 7
        CASE 0x3C5
            IF _sequencerIndex < _sequencer:Length
                _sequencer[_sequencerIndex] := value
                IF _sequencerIndex == 3 .OR. _sequencerIndex == 4
                    UpdateFontMaps()
                ENDIF
            ENDIF
        CASE 0x3CE
            _graphicsIndex := value & 15
        CASE 0x3CF
            IF _graphicsIndex < _graphics:Length
                _graphics[_graphicsIndex] := value
            ENDIF
        OTHERWISE
            RETURN FALSE
        END SWITCH
        RETURN TRUE
    END METHOD

    PRIVATE METHOD UpdateFontMaps() AS VOID
        VAR count := IIF((_sequencer[4] & 2) != 0,_memory:Mode:Profile:VideoMemory/65536,1)
        VAR mapA := ((_sequencer[3] >> 2) & 3) & (count-1)
        VAR mapB := (_sequencer[3] & 3) & (count-1)
        _memory:SelectFontMaps(mapA,mapB)
    END METHOD

    PRIVATE METHOD Offset(address AS INT) AS INT
        IF (MiscOutput & 2) == 0
            RETURN -1
        ENDIF
        LOCAL start AS INT
        LOCAL length AS INT
        SWITCH (_graphics[6] >> 2) & 3
        CASE 0
            start := 0xA0000
            length := 131072
        CASE 1
            start := 0xA0000
            length := 65536
        CASE 2
            start := 0xB0000
            length := 32768
        OTHERWISE
            start := 0xB8000
            length := 32768
        END SWITCH
        RETURN IIF(address >= start .AND. address < start+length,address-start,-1)
    END METHOD

    PRIVATE METHOD PlaneOffset(offset AS INT, oddEven AS LOGIC) AS INT
        VAR address := IIF(oddEven .AND. (_graphics[6] & 2) != 0,(offset >> 1)+IIF((MiscOutput & 32) != 0,32768,0),offset)
        RETURN IIF((_sequencer[4] & 2) == 0,address & 0x3FFF,address & 65535)
    END METHOD

    PUBLIC METHOD TryRead(address AS INT, value OUT BYTE) AS LOGIC
        value := 0
        VAR offset := Offset(address)
        IF offset < 0
            RETURN FALSE
        ENDIF
        VAR oddEven := (_graphics[5] & 0x10) != 0
        VAR planeAddress := PlaneOffset(offset,oddEven)
        FOR VAR plane := 0 UPTO 3
            _latches[plane] := _memory:ReadPlane(plane,planeAddress)
        NEXT
        IF (_graphics[5] & 8) == 0
            VAR selected := IIF(oddEven,(_graphics[4] & 2) | (offset & 1),_graphics[4] & 3)
            value := _latches[selected]
        ELSE
            VAR compared := 255
            FOR VAR plane := 0 UPTO 3
                VAR mask := 1 << plane
                IF (_graphics[7] & mask) != 0
                    VAR latch := (INT)_latches[plane]
                    compared := compared & IIF((_graphics[2] & mask) != 0,latch,latch ~ 255)
                ENDIF
            NEXT
            value := (BYTE)(compared & 255)
        ENDIF
        RETURN TRUE
    END METHOD

    PUBLIC METHOD TryWrite(address AS INT, value AS BYTE) AS LOGIC
        VAR offset := Offset(address)
        IF offset < 0
            RETURN FALSE
        ENDIF
        VAR oddEven := (_sequencer[4] & 4) == 0
        VAR planeAddress := PlaneOffset(offset,oddEven)
        VAR mapMask := (INT)_sequencer[2] & IIF(oddEven,IIF((offset & 1) == 0,5,10),15)
        VAR writeMode := _graphics[5] & 3
        VAR rotateCount := _graphics[3] & 7
        VAR rotated := (((INT)value >> rotateCount) | ((INT)value << (8-rotateCount))) & 255
        FOR VAR plane := 0 UPTO 3
            VAR mask := 1 << plane
            IF (mapMask & mask) == 0
                LOOP
            ENDIF
            VAR latch := (INT)_latches[plane]
            LOCAL dataValue AS INT
            SWITCH writeMode
            CASE 0
                dataValue := IIF((_graphics[1] & mask) != 0,IIF((_graphics[0] & mask) != 0,255,0),rotated)
            CASE 1
                _memory:WritePlane(plane,planeAddress,(BYTE)latch)
                LOOP
            CASE 2
                dataValue := IIF(((INT)value & mask) != 0,255,0)
            OTHERWISE
                // EGA defines write modes 0, 1 and 2.
                LOOP
            END SWITCH
            SWITCH (_graphics[3] >> 3) & 3
            CASE 1
                dataValue := dataValue & latch
            CASE 2
                dataValue := dataValue | latch
            CASE 3
                dataValue := dataValue ~ latch
            END SWITCH
            VAR bitMask := (INT)_graphics[8]
            _memory:WritePlane(plane,planeAddress,(BYTE)((dataValue & bitMask) | (latch & ~bitMask)))
        NEXT
        RETURN TRUE
    END METHOD
END CLASS
