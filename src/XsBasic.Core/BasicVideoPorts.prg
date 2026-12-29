USING System
NAMESPACE XsBasic.Core

// Ports address the same adapter registers and bytes that feed snapshots.
// Geometry is selected by BASIC SCREEN. Retrace is modeled from a monotonic
// clock at the selected adapter's nominal refresh frequency.
INTERNAL SEALED CLASS BasicVideoPorts
    PRIVATE INITONLY _video AS BasicVideoState
    PRIVATE INITONLY _memory AS BasicVideoMemory
    PRIVATE INITONLY _clock AS TimeProvider
    PRIVATE INITONLY _started AS INT64
    PRIVATE INITONLY _crtc := BYTE[]{25} AS BYTE[]
    // IBM PC/XT Technical Reference, BIOS M7 table of mode sets.
    PRIVATE STATIC INITONLY _legacyModes := <BYTE>{0x2C,0x28,0x2D,0x29,0x2A,0x2E,0x1E,0x29} AS BYTE[]
    PRIVATE _crtcIndex AS INT
    PRIVATE _modeControl AS BYTE
    PRIVATE _attributeIndex AS INT
    PRIVATE _attributeDataNext AS LOGIC
    PRIVATE _paletteEnabled AS LOGIC
    PRIVATE _borderOverride := -1 AS INT
    PUBLIC PROPERTY PlaneMask AS INT AUTO GET PRIVATE SET := 15
    PUBLIC PROPERTY PixelPan AS INT AUTO GET PRIVATE SET
    PUBLIC PROPERTY CursorAddressOverride AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CursorShapeOverride AS LOGIC AUTO GET PRIVATE SET
    PUBLIC PROPERTY CrtcBase AS INT => IIF(_memory:Controller != NULL,_memory:Controller:CrtcBase,IIF(_video:Mode:Profile:IsMonochrome,0x3B4,0x3D4))
    PUBLIC PROPERTY DisplayEnabled AS LOGIC => IIF(_memory:Controller != NULL,_paletteEnabled .AND. _memory:Controller:DisplayEnabled,(_modeControl & 8) != 0)
    PUBLIC PROPERTY BlinkEnabled AS LOGIC => IIF(_memory:Controller != NULL,(_modeControl & 8) != 0,(_modeControl & 32) != 0)
    PUBLIC PROPERTY StartAddress AS INT => ((INT)_crtc[12] << 8)+(INT)_crtc[13]
    PUBLIC PROPERTY DisplayByteOffset AS INT => IIF(_video:Mode:ScreenMode >= 7,StartAddress,StartAddress*2)
    PUBLIC PROPERTY CursorAddress AS INT => ((INT)_crtc[14] << 8)+(INT)_crtc[15]
    PUBLIC PROPERTY CursorStart AS INT => _crtc[10] & 31
    PUBLIC PROPERTY CursorEnd AS INT => _crtc[11] & 31
    PUBLIC PROPERTY CursorEnabled AS LOGIC => (_crtc[10] & 32) == 0
    PUBLIC PROPERTY ModeControl AS BYTE => _modeControl

    PUBLIC CONSTRUCTOR(video AS BasicVideoState, memory AS BasicVideoMemory, clock AS TimeProvider)
        _video := video
        _memory := memory
        _clock := clock
        _started := clock:GetTimestamp()
    END CONSTRUCTOR

    PUBLIC METHOD ResetMode(visiblePage AS INT, colorburst AS INT) AS VOID
        Array.Clear(_crtc)
        _crtcIndex := 0
        _attributeIndex := 0
        _attributeDataNext := FALSE
        _paletteEnabled := TRUE
        _borderOverride := -1
        PlaneMask := 15
        PixelPan := 0
        IF _memory:Controller != NULL
            _modeControl := (BYTE)(8 | IIF(_video:Mode:IsGraphics,1,0) | IIF(_video:Mode:Profile:IsMonochrome,6,0))
        ELSE
            _modeControl := _legacyModes[_video:BiosModeNumber(colorburst)]
        ENDIF
        CursorShapeOverride := FALSE
        SelectPage(visiblePage)
    END METHOD

    PUBLIC METHOD SelectPage(pageNumber AS INT) AS VOID
        VAR mode := _video:Mode
        VAR address := pageNumber*IIF(mode:ScreenMode >= 7,mode:PlanePageStride,mode:VideoPageBytes/2)
        _crtc[12] := (BYTE)((address >> 8) & 255)
        _crtc[13] := (BYTE)(address & 255)
        CursorAddressOverride := FALSE
    END METHOD

    PUBLIC METHOD BasicCursorChanged(shapeChanged AS LOGIC) AS VOID
        CursorAddressOverride := FALSE
        IF shapeChanged
            CursorShapeOverride := FALSE
        ENDIF
    END METHOD

    PUBLIC METHOD BasicPaletteChanged() AS VOID
        _paletteEnabled := TRUE
        _attributeDataNext := FALSE
    END METHOD

    PUBLIC METHOD BasicBorderChanged() AS VOID
        _borderOverride := -1
    END METHOD

    INTERNAL METHOD BiosAttribute(index AS INT, attribute AS BYTE) AS VOID
        _attributeIndex := index
        _paletteEnabled := FALSE
        _attributeDataNext := TRUE
        WriteAttribute(attribute)
        _paletteEnabled := TRUE
        _attributeDataNext := FALSE
        _video:MarkChanged()
    END METHOD

    PUBLIC METHOD BorderColor(defaultColor AS INT) AS INT
        RETURN IIF(_borderOverride < 0,defaultColor,_borderOverride)
    END METHOD

    PUBLIC METHOD Read(port AS INT) AS INT
        IF port == CrtcBase+6
            _attributeDataNext := FALSE
            RETURN Status()
        ENDIF
        IF port == 0x3C2 .AND. _memory:Controller != NULL
            RETURN IIF((Status() & 8) == 0,128,0)
        ENDIF
        VAR firstReadable := IIF(_memory:Controller != NULL,12,14)
        IF port == CrtcBase+1 .AND. _crtcIndex >= firstReadable .AND. _crtcIndex <= 15
            SynchronizeCursor()
            RETURN _crtc[_crtcIndex]
        ENDIF
        RETURN 0
    END METHOD

    PRIVATE METHOD Status() AS INT
        VAR elapsed := _clock:GetElapsedTime(_started,_clock:GetTimestamp()):TotalSeconds
        VAR position := elapsed*_video:Mode:Profile:RefreshHz
        VAR phase := position-Math.Floor(position)
        VAR scanline := phase*(_video:Mode:PixelHeight+45)
        VAR horizontal := scanline-Math.Floor(scanline)
        VAR retrace := phase >= 0.9
        RETURN IIF(retrace,8,0) | IIF(retrace .OR. horizontal >= 0.8,1,0)
    END METHOD

    PRIVATE METHOD SynchronizeCursor() AS VOID
        IF !CursorAddressOverride
            VAR address := _video:BasicVisibleCursorAddress()
            _crtc[14] := (BYTE)((address >> 8) & 255)
            _crtc[15] := (BYTE)(address & 255)
        ENDIF
        IF !CursorShapeOverride
            _crtc[10] := (BYTE)(_video:CursorStart | IIF(_video:CursorVisible,0,32))
            _crtc[11] := (BYTE)_video:CursorEnd
        ENDIF
    END METHOD

    PUBLIC METHOD Write(port AS INT, value AS BYTE) AS VOID
        IF port == CrtcBase
            _crtcIndex := value & 31
            RETURN
        ENDIF
        IF port == CrtcBase+1
            IF _crtcIndex < _crtc:Length
                SynchronizeCursor()
                _crtc[_crtcIndex] := value
                IF _crtcIndex == 14 .OR. _crtcIndex == 15
                    CursorAddressOverride := TRUE
                ELSEIF _crtcIndex == 10 .OR. _crtcIndex == 11
                    CursorShapeOverride := TRUE
                ENDIF
                _video:MarkChanged()
            ENDIF
            RETURN
        ENDIF
        IF _memory:Controller != NULL
            IF port == 0x3C0
                WriteAttribute(value)
            ELSEIF !_memory:Controller:WritePort(port,value)
                RETURN
            ENDIF
            _video:MarkChanged()
        ELSEIF port == CrtcBase+4
            _modeControl := value
            IF _video:Mode:Profile:Adapter == BasicVideoAdapter.Cga
                _video:ApplyCgaPortColorburst(IIF((value & 4) != 0,1,0))
            ENDIF
            _video:MarkChanged()
        ELSEIF port == 0x3D9 .AND. _video:Mode:Profile:Adapter == BasicVideoAdapter.Cga
            _video:ApplyCgaPortColor(value)
            _video:MarkChanged()
        ENDIF
    END METHOD

    PRIVATE METHOD WriteAttribute(value AS BYTE) AS VOID
        IF !_attributeDataNext
            _attributeIndex := value & 31
            _paletteEnabled := (value & 32) != 0
            _attributeDataNext := TRUE
            RETURN
        ENDIF
        _attributeDataNext := FALSE
        SWITCH _attributeIndex
        CASE 0x10
            _modeControl := value
            _memory:SetLineGraphics((value & 4) != 0)
        CASE 0x11
            _borderOverride := IIF(_video:Mode:Profile:IsMonochrome,BasicVideoPalette.MonoLevel(0),BasicVideoPalette.EgaColor(value & 63))
        CASE 0x12
            PlaneMask := value & 15
        CASE 0x13
            PixelPan := value & 15
        OTHERWISE
            IF _attributeIndex < 16 .AND. !_paletteEnabled
                _video:ApplyHardwarePalette(_attributeIndex,value)
            ENDIF
        END SWITCH
    END METHOD
END CLASS
