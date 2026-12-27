USING System
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    INTERNAL METHOD BasicVisibleCursorAddress() AS INT
        VAR shown := _pages[VisiblePage]
        RETURN VisiblePage*(_mode:VideoPageBytes/2)+(shown:Row-1)*Width+Math.Min(shown:Column,Width-1)
    END METHOD

    INTERNAL METHOD ApplyHardwarePalette(attribute AS INT, value AS INT) AS VOID
        _palette:SetHardwareColor(attribute,value)
    END METHOD

    INTERNAL METHOD ApplyCgaPortColor(value AS INT) AS VOID
        IF _mode:ScreenMode == 0
            Border := value & 15
        ELSE
            _palette:SetCgaPortColor(value)
            Background := _palette:BackgroundColorNumber
        ENDIF
    END METHOD

    INTERNAL METHOD ApplyCgaPortColorburst(value AS INT) AS VOID
        IF _mode:ScreenMode == 1
            _colorburst := value
            _palette:SetCgaPortColorburst(value)
            Background := _palette:BackgroundColorNumber
        ENDIF
    END METHOD
    PUBLIC METHOD TryReadGuestByte(address AS INT, value OUT BYTE) AS LOGIC
        IF _memory:TryRead(address,OUT value)
            RETURN TRUE
        ENDIF
        // The conventional IBM BIOS 8x8 ROM character table is at F000:FA6E.
        VAR glyphOffset := address-0xFFA6E
        IF glyphOffset >= 0 .AND. glyphOffset < 1024
            value := (BYTE)BasicBitmapFont.Cga8x8:RowMask((BYTE)(glyphOffset/8),glyphOffset%8)
            RETURN TRUE
        ENDIF
        RETURN TryReadBiosVideo(address,OUT value)
    END METHOD

    PUBLIC METHOD TryWriteGuestByte(address AS INT, value AS BYTE) AS LOGIC
        IF !_memory:TryWrite(address,value)
            RETURN FALSE
        ENDIF
        Revision++
        RETURN TRUE
    END METHOD

    PRIVATE PROPERTY BiosPageStride AS INT => IIF(_mode:ScreenMode >= 7,_mode:PlanePageStride,_mode:VideoPageBytes)

    PRIVATE METHOD BiosModeNumber() AS INT
        SWITCH _mode:ScreenMode
        CASE 0
            IF _mode:Profile:IsMonochrome
                RETURN 7
            ENDIF
            RETURN IIF(Width == 40,1,3)
        CASE 1
            RETURN IIF(_colorburst == 0,4,5)
        CASE 2
            RETURN 6
        CASE 7
            RETURN 0x0D
        CASE 8
            RETURN 0x0E
        CASE 9
            RETURN 0x10
        OTHERWISE
            RETURN 0x0F
        END SWITCH
    END METHOD

    PRIVATE METHOD TryReadBiosVideo(address AS INT, value OUT BYTE) AS LOGIC
        value := 0
        SWITCH address
        CASE 0x410
            value := (BYTE)IIF(_mode:Profile:IsMonochrome,0x30,IIF(Width == 40,0x10,0x20))
        CASE 0x411
            value := 0
        CASE 0x449
            value := (BYTE)BiosModeNumber()
        CASE 0x44A
            value := (BYTE)Width
        CASE 0x44B
            value := 0
        CASE 0x44C
            value := (BYTE)(BiosPageStride & 255)
        CASE 0x44D
            value := (BYTE)((BiosPageStride >> 8) & 255)
        CASE 0x44E
            value := (BYTE)((VisiblePage*BiosPageStride) & 255)
        CASE 0x44F
            value := (BYTE)(((VisiblePage*BiosPageStride) >> 8) & 255)
        CASE 0x460
            value := (BYTE)CursorEnd
        CASE 0x461
            value := (BYTE)(CursorStart | IIF(CursorVisible,0,32))
        CASE 0x462
            value := (BYTE)VisiblePage
        CASE 0x463
            value := IIF(_mode:Profile:IsMonochrome,(BYTE)0xB4,(BYTE)0xD4)
        CASE 0x464
            value := 3
        CASE 0x465
            value := Ports:ModeControl
        CASE 0x466
            IF _mode:Profile:Adapter == BasicVideoAdapter.Cga
                value := (BYTE)IIF(_mode:ScreenMode == 0,Border,_palette:CgaColorRegister)
            ENDIF
        CASE 0x484
            value := (BYTE)(_mode:Rows-1)
        CASE 0x485
            value := (BYTE)_mode:CellHeight
        CASE 0x486
            value := 0
        CASE 0x487
            IF _mode:Profile:IsEga
                value := (BYTE)((_mode:Profile:VideoMemory/65536-1) << 5)
            ENDIF
        OTHERWISE
            IF address >= 0x450 .AND. address <= 0x45F
                VAR pageNumber := (address-0x450)/2
                IF pageNumber < PageCount
                    VAR page := _pages[pageNumber]
                    value := (BYTE)IIF((address & 1) == 0,Math.Min(page:Column,Width-1),page:Row-1)
                ENDIF
            ELSE
                RETURN FALSE
            ENDIF
        END SWITCH
        RETURN TRUE
    END METHOD
END CLASS
