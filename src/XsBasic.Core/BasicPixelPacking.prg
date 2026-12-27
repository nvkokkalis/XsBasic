NAMESPACE XsBasic.Core

// Packed CGA rows and planar EGA rows both put the leftmost pixel in the
// most significant bits of a byte. A planar row contains one run per plane.
INTERNAL SEALED CLASS BasicPixelPacking
    PUBLIC PROPERTY BitsPerPixel AS INT AUTO GET
    PUBLIC PROPERTY Planar AS LOGIC AUTO GET
    PUBLIC PROPERTY PlaneCount AS INT => IIF(Planar,BitsPerPixel,1)
    PRIVATE PROPERTY BitsPerPlane AS INT => IIF(Planar,1,BitsPerPixel)

    PUBLIC CONSTRUCTOR(mode AS BasicDisplayMode)
        SELF:BitsPerPixel := IIF(mode:AttributeCount == 16,4,IIF(mode:AttributeCount == 4,2,1))
        SELF:Planar := mode:ScreenMode >= 7
    END CONSTRUCTOR

    PUBLIC METHOD PlaneStride(width AS INT) AS INT
        RETURN (width*BitsPerPlane+7)/8
    END METHOD

    PUBLIC METHOD RowSize(width AS INT) AS INT
        RETURN PlaneStride(width)*PlaneCount
    END METHOD

    PUBLIC METHOD ReadPixel(bytes AS BYTE[], start AS INT, stride AS INT, x AS INT) AS INT
        IF !Planar
            VAR bit := x*BitsPerPixel
            RETURN ((INT)bytes[start+bit/8] >> (8-BitsPerPixel-bit%8)) & ((1 << BitsPerPixel)-1)
        ENDIF
        VAR value := 0
        VAR mask := 0x80 >> (x%8)
        FOR VAR plane := 0 UPTO PlaneCount-1
            IF ((INT)bytes[start+plane*stride+x/8] & mask) != 0
                value := value | (1 << plane)
            ENDIF
        NEXT
        RETURN value
    END METHOD

    PUBLIC METHOD WritePixel(bytes AS BYTE[], start AS INT, stride AS INT, x AS INT, attribute AS INT) AS VOID
        IF !Planar
            VAR bit := x*BitsPerPixel
            VAR shift := 8-BitsPerPixel-bit%8
            VAR mask := ((1 << BitsPerPixel)-1) << shift
            VAR index := start+bit/8
            bytes[index] := (BYTE)(((INT)bytes[index] & ~mask) | ((attribute << shift) & mask))
        ELSE
            VAR mask := 0x80 >> (x%8)
            FOR VAR plane := 0 UPTO PlaneCount-1
                VAR index := start+plane*stride+x/8
                bytes[index] := (BYTE)(((INT)bytes[index] & ~mask) | IIF((attribute & (1 << plane)) != 0,mask,0))
            NEXT
        ENDIF
    END METHOD
END CLASS
