USING System
NAMESPACE XsBasic.Core

// The adapter owns the display bytes. BASIC pages are views of these bytes,
// including CGA scanline banks and EGA's four physical memory planes.
INTERNAL SEALED PARTIAL CLASS BasicVideoMemory
    PRIVATE INITONLY _profile AS BasicVideoProfile
    PRIVATE INITONLY _bytes AS BYTE[]
    PRIVATE _mode AS BasicDisplayMode
    PRIVATE _font AS BasicBitmapFont
    PRIVATE _alternateFont AS BasicBitmapFont
    PRIVATE _fontDirty AS LOGIC
    PRIVATE _fontMapA AS INT
    PRIVATE _fontMapB AS INT
    PRIVATE _lineGraphics := TRUE AS LOGIC
    PUBLIC PROPERTY Controller AS BasicEgaController? AUTO GET
    PUBLIC PROPERTY AlternateFont AS BasicBitmapFont => _alternateFont
    PUBLIC PROPERTY PlaneLength AS INT => _bytes:Length/4
    PUBLIC PROPERTY Mode AS BasicDisplayMode => _mode
    PRIVATE PROPERTY PairedPlanes AS LOGIC => _mode:ScreenMode == 9 .AND. _profile:VideoMemory == 65536
    PRIVATE PROPERTY PackedBits AS INT => IIF(_mode:ScreenMode == 1,2,1)

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode)
        _profile := mode:Profile
        _bytes := BYTE[]{_profile:VideoMemory}
        _mode := mode
        _font := mode:Font
        _alternateFont := mode:Font
        IF _profile:IsEga
            Controller := BasicEgaController{SELF}
        ENDIF
    END CONSTRUCTOR

    PUBLIC METHOD SelectMode(mode AS BasicDisplayMode) AS VOID
        _mode := mode
        _font := mode:Font
        _alternateFont := mode:Font
        _fontDirty := FALSE
        _fontMapA := 0
        _fontMapB := 0
        _lineGraphics := TRUE
        Controller?:Reset(mode)
        IF _profile:IsEga .AND. !mode:IsGraphics
            // IBM EGA text modes put character-generator rows in plane 2,
            // with each character occupying a 32-byte slot.
            Array.Clear(_bytes,2*PlaneLength,Math.Min(8192,PlaneLength))
            FOR VAR character := 0 UPTO 255
                FOR VAR row := 0 UPTO mode:CellHeight-1
                    VAR mask := mode:Font:RowMask((BYTE)character,row)
                    _bytes[2*PlaneLength+character*32+row] := (BYTE)IIF(mode:CellWidth == 9,mask >> 1,mask)
                NEXT
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD ReadPlane(plane AS INT, address AS INT) AS BYTE
        RETURN _bytes[plane*PlaneLength+(address & (PlaneLength-1))]
    END METHOD

    PUBLIC METHOD WritePlane(plane AS INT, address AS INT, value AS BYTE) AS VOID
        _bytes[plane*PlaneLength+(address & (PlaneLength-1))] := value
        IF plane == 2 .AND. !_mode:IsGraphics
            _fontDirty := TRUE
        ENDIF
    END METHOD

    PRIVATE METHOD ReadCompatibilityByte(address AS INT) AS BYTE
        IF !_profile:IsEga
            RETURN _bytes[address & (_bytes:Length-1)]
        ENDIF
        IF _mode:ScreenMode == 2
            RETURN ReadPlane(0,address)
        ENDIF
        RETURN ReadPlane(address & 1,address >> 1)
    END METHOD

    PRIVATE METHOD WriteCompatibilityByte(address AS INT, value AS BYTE) AS VOID
        IF !_profile:IsEga
            _bytes[address & (_bytes:Length-1)] := value
        ELSEIF _mode:ScreenMode == 2
            WritePlane(0,address,value)
        ELSE
            WritePlane(address & 1,address >> 1,value)
        ENDIF
    END METHOD

    PRIVATE METHOD ReadColorPlane(plane AS INT, address AS INT) AS BYTE
        // A 64 KiB EGA in 640x350 mode chains two 16 KiB physical maps
        // for each 32 KiB logical bitplane. Monochrome uses maps 0 and 2.
        IF PairedPlanes
            RETURN ReadPlane(plane*2+(address & 1),address >> 1)
        ENDIF
        RETURN ReadPlane(IIF(_mode:ScreenMode == 10,plane*2,plane),address)
    END METHOD

    PRIVATE METHOD WriteColorPlane(plane AS INT, address AS INT, value AS BYTE) AS VOID
        IF PairedPlanes
            WritePlane(plane*2+(address & 1),address >> 1,value)
        ELSEIF _mode:ScreenMode == 10
            WritePlane(plane*2,address,value)
            WritePlane(plane*2+1,address,value)
        ELSE
            WritePlane(plane,address,value)
        ENDIF
    END METHOD

    PUBLIC METHOD ReadCell(page AS INT, index AS INT, character OUT BYTE, attribute OUT BYTE) AS VOID
        ReadDisplayCell(page*_mode:VideoPageBytes,index,OUT character,OUT attribute)
    END METHOD

    PUBLIC METHOD ReadDisplayCell(start AS INT, index AS INT, character OUT BYTE, attribute OUT BYTE) AS VOID
        VAR address := start+index*2
        character := ReadCompatibilityByte(address)
        attribute := ReadCompatibilityByte(address+1)
    END METHOD

    PUBLIC METHOD ReadGraphicCell(start AS INT, pan AS INT, index AS INT, character OUT BYTE, attribute OUT BYTE) AS VOID
        VAR x := (index % _mode:Columns)*_mode:CellWidth
        VAR y := (index / _mode:Columns)*_mode:CellHeight
        VAR masks := INT[]{_mode:CellHeight}
        VAR foreground := (BYTE)0
        FOR VAR scanline := 0 UPTO _mode:CellHeight-1
            VAR mask := 0
            FOR VAR column := 0 UPTO _mode:CellWidth-1
                VAR colorIndex := ReadDisplayPixel(start,x+column+pan,y+scanline)
                mask <<= 1
                IF colorIndex != 0
                    mask |= 1
                    foreground := colorIndex
                ENDIF
            NEXT
            masks[scanline] := mask
        NEXT
        // Graphics BIOS character reads compare glyph masks.
        attribute := foreground
        character := _mode:Font:FindGlyph(masks)
    END METHOD

    PUBLIC METHOD WriteCell(page AS INT, index AS INT, character AS BYTE, attribute AS BYTE) AS VOID
        VAR address := page*_mode:VideoPageBytes+index*2
        WriteCompatibilityByte(address,character)
        WriteCompatibilityByte(address+1,attribute)
    END METHOD

    PRIVATE METHOD CgaAddress(byteColumn AS INT, y AS INT) AS INT
        RETURN (y/2)*80+(y & 1)*8192+byteColumn
    END METHOD

    PRIVATE METHOD PlanarAddress(page AS INT, byteColumn AS INT, y AS INT) AS INT
        RETURN page*_mode:PlanePageStride+y*_mode:BytesPerScanline+byteColumn
    END METHOD

    PUBLIC METHOD ReadPixel(page AS INT, x AS INT, y AS INT) AS BYTE
        RETURN ReadDisplayPixel(IIF(_mode:ScreenMode >= 7,page*_mode:PlanePageStride,0),x,y)
    END METHOD

    PRIVATE METHOD ReadDisplayPixel(start AS INT, x AS INT, y AS INT) AS BYTE
        IF _mode:ScreenMode <= 2
            VAR bit := x*PackedBits
            VAR encoded := ReadCompatibilityByte(start+CgaAddress(bit/8,y))
            RETURN (BYTE)(((INT)encoded >> (8-PackedBits-bit%8)) & (_mode:AttributeCount-1))
        ENDIF
        VAR address := start+y*_mode:BytesPerScanline+x/8
        VAR mask := 0x80 >> (x & 7)
        VAR attribute := 0
        FOR VAR plane := 0 UPTO _mode:PlaneCount-1
            IF ((INT)ReadColorPlane(plane,address) & mask) != 0
                attribute := attribute | (1 << plane)
            ENDIF
        NEXT
        RETURN (BYTE)attribute
    END METHOD

    PUBLIC METHOD WritePixel(page AS INT, x AS INT, y AS INT, attribute AS BYTE) AS VOID
        IF _mode:ScreenMode <= 2
            VAR bit := x*PackedBits
            VAR address := CgaAddress(bit/8,y)
            VAR shift := 8-PackedBits-bit%8
            VAR mask := (_mode:AttributeCount-1) << shift
            VAR encoded := (INT)ReadCompatibilityByte(address)
            WriteCompatibilityByte(address,(BYTE)((encoded & ~mask) | (((INT)attribute << shift) & mask)))
        ELSE
            VAR address := PlanarAddress(page,x/8,y)
            VAR mask := 0x80 >> (x & 7)
            FOR VAR plane := 0 UPTO _mode:PlaneCount-1
                VAR encoded := (INT)ReadColorPlane(plane,address)
                WriteColorPlane(plane,address,(BYTE)((encoded & ~mask) | IIF(((INT)attribute & (1 << plane)) != 0,mask,0)))
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD FillSpan(page AS INT, y AS INT, first AS INT, count AS INT, attribute AS BYTE) AS VOID
        VAR groupSize := IIF(_mode:ScreenMode <= 2,8/PackedBits,8)
        VAR finish := first+count
        VAR x := first
        DO WHILE x < finish .AND. x%groupSize != 0
            WritePixel(page,x,y,attribute)
            x++
        ENDDO
        DO WHILE x+groupSize <= finish
            IF _mode:ScreenMode <= 2
                VAR encoded := (INT)attribute*IIF(PackedBits == 2,0x55,0xFF)
                WriteCompatibilityByte(CgaAddress(x/groupSize,y),(BYTE)encoded)
            ELSE
                VAR address := PlanarAddress(page,x/8,y)
                FOR VAR plane := 0 UPTO _mode:PlaneCount-1
                    WriteColorPlane(plane,address,IIF(((INT)attribute & (1 << plane)) != 0,(BYTE)255,(BYTE)0))
                NEXT
            ENDIF
            x += groupSize
        ENDDO
        DO WHILE x < finish
            WritePixel(page,x,y,attribute)
            x++
        ENDDO
    END METHOD

    PUBLIC METHOD CopyScanline(page AS INT, source AS INT, destination AS INT) AS VOID
        IF _mode:ScreenMode <= 2
            VAR fromAddress := CgaAddress(0,source)
            VAR toAddress := CgaAddress(0,destination)
            FOR VAR index := 0 UPTO 79
                WriteCompatibilityByte(toAddress+index,ReadCompatibilityByte(fromAddress+index))
            NEXT
        ELSE
            VAR fromAddress := PlanarAddress(page,0,source)
            VAR toAddress := PlanarAddress(page,0,destination)
            FOR VAR plane := 0 UPTO _mode:PlaneCount-1
                FOR VAR index := 0 UPTO _mode:BytesPerScanline-1
                    WriteColorPlane(plane,toAddress+index,ReadColorPlane(plane,fromAddress+index))
                NEXT
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD ClearPage(page AS INT, attribute AS BYTE) AS VOID
        IF !_mode:IsGraphics
            FOR VAR index := 0 UPTO _mode:VideoPageBytes/2-1
                WriteCell(page,index,32,attribute)
            NEXT
        ELSEIF _mode:ScreenMode <= 2
            FOR VAR index := 0 UPTO 16383
                WriteCompatibilityByte(index,0)
            NEXT
        ELSEIF PairedPlanes
            Array.Clear(_bytes)
        ELSE
            FOR VAR plane := 0 UPTO 3
                Array.Clear(_bytes,plane*PlaneLength+page*_mode:PlanePageStride,_mode:PlanePageStride)
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD CopyPage(source AS INT, destination AS INT) AS VOID
        IF source == destination
            RETURN
        ENDIF
        IF !_mode:IsGraphics
            VAR sourceStart := source*_mode:VideoPageBytes
            VAR destinationStart := destination*_mode:VideoPageBytes
            FOR VAR index := 0 UPTO _mode:VideoPageBytes-1
                WriteCompatibilityByte(destinationStart+index,ReadCompatibilityByte(sourceStart+index))
            NEXT
        ELSE
            VAR stride := _mode:PlanePageStride
            FOR VAR plane := 0 UPTO 3
                Array.Copy(_bytes,plane*PlaneLength+source*stride,_bytes,plane*PlaneLength+destination*stride,stride)
            NEXT
        ENDIF
    END METHOD

    PUBLIC METHOD CaptureDisplayPixels(start AS INT, pan AS INT) AS BYTE[]
        VAR result := BYTE[]{_mode:PixelWidth*_mode:PixelHeight}
        FOR VAR y := 0 UPTO _mode:PixelHeight-1
            FOR VAR x := 0 UPTO _mode:PixelWidth-1
                result[y*_mode:PixelWidth+x] := ReadDisplayPixel(start,x+pan,y)
            NEXT
        NEXT
        RETURN result
    END METHOD

    PUBLIC METHOD CaptureDisplayText(start AS INT, characters OUT BYTE[], attributes OUT BYTE[]) AS VOID
        VAR count := _mode:Columns*_mode:Rows
        characters := BYTE[]{count}
        attributes := BYTE[]{count}
        FOR VAR index := 0 UPTO count-1
            characters[index] := ReadCompatibilityByte(start+index*2)
            attributes[index] := ReadCompatibilityByte(start+index*2+1)
        NEXT
    END METHOD

    PUBLIC METHOD SelectFontMaps(mapA AS INT, mapB AS INT) AS VOID
        IF _fontMapA != mapA .OR. _fontMapB != mapB
            _fontMapA := mapA
            _fontMapB := mapB
            _fontDirty := !_mode:IsGraphics
        ENDIF
    END METHOD

    PUBLIC METHOD SetLineGraphics(enabled AS LOGIC) AS VOID
        IF enabled != _lineGraphics
            _lineGraphics := enabled
            _fontDirty := !_mode:IsGraphics
        ENDIF
    END METHOD

    PUBLIC METHOD CaptureFont() AS BasicBitmapFont
        IF _fontDirty
            _font := ReadFont(_fontMapB)
            _alternateFont := IIF(_fontMapA == _fontMapB,_font,ReadFont(_fontMapA))
            _fontDirty := FALSE
        ENDIF
        RETURN _font
    END METHOD

    PRIVATE METHOD ReadFont(bank AS INT) AS BasicBitmapFont
        VAR masks := INT[]{256*_mode:CellHeight}
        FOR VAR character := 0 UPTO 255
            FOR VAR row := 0 UPTO _mode:CellHeight-1
                VAR mask := (INT)ReadPlane(2,bank*8192+character*32+row)
                IF _mode:CellWidth == 9
                    mask := (mask << 1) | IIF(_lineGraphics .AND. character >= 0xC0 .AND. character <= 0xDF,mask & 1,0)
                ENDIF
                masks[character*_mode:CellHeight+row] := mask
            NEXT
        NEXT
        RETURN BasicBitmapFont{_mode:CellWidth,_mode:CellHeight,masks}
    END METHOD

    PRIVATE METHOD ApertureOffset(address AS INT) AS INT
        VAR planar := _profile:IsEga .AND. _mode:ScreenMode >= 7
        VAR first := IIF(planar,0xA0000,IIF(_profile:IsMonochrome,0xB0000,0xB8000))
        VAR length := IIF(planar,65536,32768)
        RETURN IIF(address >= first .AND. address < first+length,address-first,-1)
    END METHOD

    PUBLIC METHOD TryRead(address AS INT, value OUT BYTE) AS LOGIC
        IF Controller != NULL
            RETURN Controller:TryRead(address,OUT value)
        ENDIF
        VAR offset := ApertureOffset(address)
        value := 0
        IF offset < 0
            RETURN FALSE
        ENDIF
        value := ReadCompatibilityByte(offset)
        RETURN TRUE
    END METHOD

    PUBLIC METHOD TryWrite(address AS INT, value AS BYTE) AS LOGIC
        IF Controller != NULL
            RETURN Controller:TryWrite(address,value)
        ENDIF
        VAR offset := ApertureOffset(address)
        IF offset < 0
            RETURN FALSE
        ENDIF
        WriteCompatibilityByte(offset,value)
        RETURN TRUE
    END METHOD
END CLASS
