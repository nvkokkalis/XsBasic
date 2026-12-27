USING System
NAMESPACE XsBasic.Core

// Logical raster geometry is shared by the interpreter, snapshots and renderer.
PUBLIC SEALED CLASS BasicDisplayMode
    PUBLIC PROPERTY ScreenMode AS INT AUTO GET
    PUBLIC PROPERTY PixelWidth AS INT AUTO GET
    PUBLIC PROPERTY PixelHeight AS INT AUTO GET
    PUBLIC PROPERTY Columns AS INT AUTO GET
    PUBLIC PROPERTY Rows AS INT AUTO GET
    PUBLIC PROPERTY CellWidth AS INT AUTO GET
    PUBLIC PROPERTY CellHeight AS INT AUTO GET
    PUBLIC PROPERTY PageCount AS INT AUTO GET
    PUBLIC PROPERTY AspectWidth AS INT AUTO GET
    PUBLIC PROPERTY AspectHeight AS INT AUTO GET
    PUBLIC PROPERTY Profile AS BasicVideoProfile AUTO GET
    PUBLIC PROPERTY Font AS BasicBitmapFont AUTO GET
    PUBLIC PROPERTY AttributeCount AS INT AUTO GET
    PUBLIC PROPERTY ColorCount AS INT AUTO GET
    PUBLIC PROPERTY IsGraphics AS LOGIC => ScreenMode != 0
    PUBLIC PROPERTY BytesPerScanline AS INT => IIF(!IsGraphics,Columns*2,IIF(ScreenMode <= 2,80,PixelWidth/8))
    PUBLIC PROPERTY VideoPageBytes AS INT
        GET
            SWITCH ScreenMode
            CASE 0
                RETURN IIF(Columns == 40,2048,4096)
            CASE 1
            CASE 2
                RETURN 16384
            CASE 7
                RETURN 32768
            CASE 8
                RETURN 65536
            CASE 9
                RETURN IIF(AttributeCount == 4,65536,131072)
            CASE 10
                RETURN 131072
            END SWITCH
            RETURN PixelWidth*PixelHeight
        END GET
    END PROPERTY
    INTERNAL PROPERTY PlanePageStride AS INT => IIF(ScreenMode == 7,8192,IIF(ScreenMode == 8,16384,32768))
    INTERNAL PROPERTY PlaneCount AS INT => IIF(AttributeCount == 16,4,IIF(AttributeCount == 4,2,1))

    PUBLIC CONSTRUCTOR(screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, rows AS INT, pageCount AS INT)
        SELF(screenMode,pixelWidth,pixelHeight,columns,rows,pageCount,4,3)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, rows AS INT, pageCount AS INT, aspectWidth AS INT, aspectHeight AS INT)
        SELF(BasicVideoProfile.Ega,screenMode,pixelWidth,pixelHeight,columns,rows,pageCount,aspectWidth,aspectHeight,16,16,BasicBitmapFont.Ega8x14)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(profile AS BasicVideoProfile, screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, pageCount AS INT, attributes AS INT, colors AS INT, font AS BasicBitmapFont)
        SELF(profile,screenMode,pixelWidth,pixelHeight,columns,25,pageCount,4,3,attributes,colors,font)
    END CONSTRUCTOR

    PRIVATE CONSTRUCTOR(profile AS BasicVideoProfile, screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, rows AS INT, pageCount AS INT, aspectWidth AS INT, aspectHeight AS INT, attributes AS INT, colors AS INT, font AS BasicBitmapFont)
        IF pixelWidth <= 0 .OR. pixelHeight <= 0 .OR. pageCount <= 0 .OR. aspectWidth <= 0 .OR. aspectHeight <= 0
            THROW ArgumentOutOfRangeException{"geometry"}
        ENDIF
        IF columns < 0 .OR. rows < 0 .OR. (columns == 0) != (rows == 0)
            THROW ArgumentOutOfRangeException{"text geometry"}
        ENDIF
        IF columns > 0 .AND. (pixelWidth%columns != 0 .OR. pixelHeight%rows != 0)
            THROW ArgumentException{"The raster must contain whole character cells."}
        ENDIF
        IF (INT64)pixelWidth*pixelHeight > Int32.MaxValue
            THROW ArgumentOutOfRangeException{"raster size"}
        ENDIF
        SELF:ScreenMode := screenMode
        SELF:PixelWidth := pixelWidth
        SELF:PixelHeight := pixelHeight
        SELF:Columns := columns
        SELF:Rows := rows
        SELF:CellWidth := IIF(columns > 0,pixelWidth/columns,0)
        SELF:CellHeight := IIF(rows > 0,pixelHeight/rows,0)
        SELF:PageCount := pageCount
        SELF:AspectWidth := aspectWidth
        SELF:AspectHeight := aspectHeight
        SELF:Profile := profile
        SELF:Font := font
        SELF:AttributeCount := attributes
        SELF:ColorCount := colors
    END CONSTRUCTOR

    PUBLIC STATIC METHOD EgaText(columns AS INT) AS BasicDisplayMode
        RETURN BasicVideoProfile.Ega:GetMode(0,columns)
    END METHOD
END CLASS
