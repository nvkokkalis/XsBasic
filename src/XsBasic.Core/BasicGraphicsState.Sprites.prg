USING System
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicSpriteAction
    Pset
    Preset
    @@And
    @@Or
    Xor
END ENUM

INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PUBLIC METHOD GetSprite(first AS BasicPixelPoint, last AS BasicPixelPoint, storage AS BasicArrayStorage, cancellation AS CancellationToken) AS VOID
        RequireSpritePoint(first:X,first:Y)
        RequireSpritePoint(last:X,last:Y)
        VAR bounds := BasicPixelBounds{Math.Min(first:X,last:X),Math.Min(first:Y,last:Y),Math.Max(first:X,last:X),Math.Max(first:Y,last:Y)}
        // GENGRP XCHGX/XCHGY retain the larger coordinates in the accumulator.
        _current := BasicPixelPoint{bounds:Right,bounds:Bottom}
        VAR packing := BasicPixelPacking{Mode}
        VAR stride := packing:PlaneStride(bounds:Width)
        VAR rowSize := packing:RowSize(bounds:Width)
        VAR size := 4+rowSize*bounds:Height
        IF storage:Kind == '$'
            THROW BasicRuntimeException{13}
        ENDIF
        IF size > storage:ByteLength
            THROW BasicRuntimeException{5}
        ENDIF
        VAR result := BYTE[]{size}
        // SCREEN 1 stores a horizontal bit count. The other standard modes
        // store a pixel count. EGA rows contain one byte-aligned run per plane.
        BasicValueBytes.WriteWord(result,0,IIF(Mode:ScreenMode == 1,bounds:Width*2,bounds:Width))
        BasicValueBytes.WriteWord(result,2,bounds:Height)
        FOR VAR row := 0 UPTO bounds:Height-1
            cancellation.ThrowIfCancellationRequested()
            FOR VAR column := 0 UPTO bounds:Width-1
                VAR attribute := (INT)_video:ReadActivePixel(bounds:Left+column,bounds:Top+row)
                packing:WritePixel(result,4+row*rowSize,stride,column,attribute)
            NEXT
        NEXT
        storage:WriteBytes(0,result)
    END METHOD

    PUBLIC METHOD PutSprite(location AS BasicPixelPoint, storage AS BasicArrayStorage, action AS BasicSpriteAction, cancellation AS CancellationToken) AS VOID
        RequireSpritePoint(location:X,location:Y)
        VAR header := storage:ReadBytes(0,4)
        VAR encodedWidth := BasicValueBytes.ReadWord(header,0)
        VAR width := encodedWidth
        VAR height := BasicValueBytes.ReadWord(header,2)
        IF Mode:ScreenMode == 1
            width /= 2
        ENDIF
        IF width <= 0 .OR. height <= 0
            THROW BasicRuntimeException{5}
        ENDIF
        RequireSpritePoint(location:X+width-1,location:Y+height-1)
        VAR packing := BasicPixelPacking{Mode}
        VAR stride := packing:PlaneStride(width)
        // ADVGRP PUT2 gives the original horizontal bit count to PGINIT.
        // A sprite imported from a different mode can have an odd bit count.
        VAR rowSize := IIF(Mode:ScreenMode == 1,(encodedWidth+7)/8,packing:RowSize(width))
        VAR bytes := storage:ReadBytes(4,rowSize*height)
        FOR VAR row := 0 UPTO height-1
            IF row%16 == 0
                Checkpoint(cancellation)
            ENDIF
            FOR VAR column := 0 UPTO width-1
                VAR incoming := packing:ReadPixel(bytes,row*rowSize,stride,column)
                VAR x := location:X+column
                VAR y := location:Y+row
                VAR previous := (INT)_video:ReadActivePixel(x,y)
                SWITCH action
                CASE BasicSpriteAction.Preset
                    incoming := incoming ~ (Mode:AttributeCount-1)
                CASE BasicSpriteAction.@@And
                    incoming := previous & incoming
                CASE BasicSpriteAction.@@Or
                    incoming := previous | incoming
                CASE BasicSpriteAction.Xor
                    incoming := previous ~ incoming
                END SWITCH
                _video:WriteActivePixel(x,y,(BYTE)incoming)
            NEXT
        NEXT
        Changed()
    END METHOD

    INTERNAL METHOD RequireSpritePoint(x AS INT, y AS INT) AS VOID
        IF !_viewport:Contains(x,y)
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD
END CLASS
