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

    PUBLIC CONSTRUCTOR(screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, rows AS INT, pageCount AS INT)
        SELF(screenMode,pixelWidth,pixelHeight,columns,rows,pageCount,4,3)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(screenMode AS INT, pixelWidth AS INT, pixelHeight AS INT, columns AS INT, rows AS INT, pageCount AS INT, aspectWidth AS INT, aspectHeight AS INT)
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
    END CONSTRUCTOR

    PUBLIC STATIC METHOD EgaText(columns AS INT) AS BasicDisplayMode
        IF columns != 40 .AND. columns != 80
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN BasicDisplayMode{0,columns*8,25*14,columns,25,4}
    END METHOD
END CLASS
