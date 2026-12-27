USING System
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicVideoState
    // BIOS video bookkeeping is guest-writable RAM. Update its fields
    // when the corresponding modeled BIOS operation runs. Raw OUTs and
    // guest writes can change the hardware and RAM independently.
    PRIVATE INITONLY _biosVideo := BYTE[]{256} AS BYTE[]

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
        IF IsBiosVideoAddress(address)
            _biosVideo[address-0x400] := value
            RETURN TRUE
        ENDIF
        IF !_memory:TryWrite(address,value)
            RETURN FALSE
        ENDIF
        Revision++
        RETURN TRUE
    END METHOD

    PRIVATE PROPERTY BiosPageStride AS INT => IIF(_mode:ScreenMode >= 7,_mode:PlanePageStride,_mode:VideoPageBytes)

    INTERNAL METHOD BiosModeNumber(colorburst AS INT) AS INT
        SWITCH _mode:ScreenMode
        CASE 0
            IF _mode:Profile:IsMonochrome
                RETURN 7
            ENDIF
            RETURN IIF(Width == 40,1,3)
        CASE 1
            RETURN IIF(colorburst == 0,4,5)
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

    PRIVATE STATIC METHOD IsBiosVideoAddress(address AS INT) AS LOGIC
        RETURN (address >= 0x449 .AND. address <= 0x466) .OR. (address >= 0x484 .AND. address <= 0x487)
    END METHOD

    PRIVATE METHOD TryReadBiosVideo(address AS INT, value OUT BYTE) AS LOGIC
        IF !IsBiosVideoAddress(address)
            value := 0
            RETURN FALSE
        ENDIF
        value := _biosVideo[address-0x400]
        RETURN TRUE
    END METHOD

    PRIVATE METHOD RefreshBiosMode() AS VOID
        _biosVideo[0x49] := (BYTE)BiosModeNumber(_colorburst)
        BasicValueBytes.WriteWord(_biosVideo,0x4A,Width)
        BasicValueBytes.WriteWord(_biosVideo,0x4C,BiosPageStride)
        RefreshBiosPage()
        RefreshBiosCursorShape()
        BasicValueBytes.WriteWord(_biosVideo,0x63,Ports:CrtcBase)
        _biosVideo[0x65] := Ports:ModeControl
        _biosVideo[0x66] := 0
        RefreshBiosColor()
        _biosVideo[0x84] := (BYTE)(_mode:Rows-1)
        BasicValueBytes.WriteWord(_biosVideo,0x85,_mode:CellHeight)
        _biosVideo[0x87] := (BYTE)IIF(_mode:Profile:IsEga,(_mode:Profile:VideoMemory/65536-1) << 5,0)
    END METHOD

    PRIVATE METHOD RefreshBiosPage() AS VOID
        BasicValueBytes.WriteWord(_biosVideo,0x4E,VisiblePage*BiosPageStride)
        _biosVideo[0x62] := (BYTE)VisiblePage
    END METHOD

    PRIVATE METHOD RefreshBiosCursor(pageNumber AS INT) AS VOID
        LOCAL position := 0 AS INT
        IF pageNumber < PageCount
            VAR page := _pages[pageNumber]
            position := Math.Min(page:Column,Width-1) | ((page:Row-1) << 8)
        ENDIF
        BasicValueBytes.WriteWord(_biosVideo,0x50+pageNumber*2,position)
    END METHOD

    PRIVATE METHOD RefreshBiosCursorShape() AS VOID
        _biosVideo[0x60] := (BYTE)CursorEnd
        _biosVideo[0x61] := (BYTE)(CursorStart | IIF(CursorVisible,0,32))
    END METHOD

    PRIVATE METHOD RefreshBiosColor() AS VOID
        IF _mode:Profile:Adapter == BasicVideoAdapter.Cga
            _biosVideo[0x66] := (BYTE)IIF(_mode:ScreenMode == 0,Border,_palette:CgaColorRegister)
        ENDIF
    END METHOD
END CLASS
