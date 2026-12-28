USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PUBLIC METHOD Paint(seed AS BasicPixelPoint, fillValue AS BasicValue?, border AS INT, background AS BasicValue?, cancellation AS CancellationToken, codePage := NULL AS BasicCodePage?) AS VOID
        RequireGraphics()
        IF background != NULL .AND. background:Kind != '$'
            THROW BasicRuntimeException{5}
        ENDIF
        IF fillValue == NULL .OR. fillValue:Kind != '$'
            VAR fillColor := IIF(fillValue == NULL,_video:Foreground,BasicArithmetic.IntegerValue(fillValue))
            PaintSolid(seed,fillColor,IIF(border == Int32.MinValue,fillColor,border),cancellation)
            RETURN
        ENDIF

        VAR pattern := BasicPaintPattern{Mode,fillValue:StringValue(),codePage}
        LOCAL backgroundPattern := NULL AS BasicPaintPattern?
        IF background != NULL
            backgroundPattern := BasicPaintPattern{Mode,background:StringValue(),codePage}
            pattern:ValidateBackground(backgroundPattern)
        ENDIF
        border := AttributeValue(IIF(border == Int32.MinValue,_video:Foreground,border))
        PaintRegion(seed,-1,border,pattern,backgroundPattern,cancellation)
    END METHOD

    PUBLIC METHOD PaintSolid(seed AS BasicPixelPoint, fillColor AS INT, border AS INT, cancellation AS CancellationToken) AS VOID
        fillColor := AttributeValue(fillColor)
        border := AttributeValue(border)
        _drawColor := fillColor
        PaintRegion(seed,fillColor,border,NULL,NULL,cancellation)
    END METHOD

    PRIVATE METHOD PaintRegion(seed AS BasicPixelPoint, fillColor AS INT, border AS INT, pattern AS BasicPaintPattern?, background AS BasicPaintPattern?, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        _current := seed
        IF !_viewport:Contains(seed:X,seed:Y)
            RETURN
        ENDIF

        // The original PAINT scans contiguous spans and queues neighboring
        // rows. A per-operation stop mask also handles patterns that paint
        // some pixels with their original color, without revisiting them.
        VAR stopped := LOGIC[]{Mode:PixelWidth*Mode:PixelHeight}
        IF pattern != NULL
            MarkExistingTiles(stopped,pattern,background,cancellation)
        ENDIF
        VAR pending := Stack<BasicPixelPoint>{}
        pending:Push(seed)
        VAR spans := 0
        DO WHILE pending:Count > 0
            VAR location := pending:Pop()
            VAR y := location:Y
            VAR left := location:X
            VAR right := location:X
            IF !CanPaint(left,y,stopped,fillColor,border)
                LOOP
            ENDIF
            DO WHILE left > _viewport:Left .AND. CanPaint(left-1,y,stopped,fillColor,border)
                left--
            ENDDO
            DO WHILE right < _viewport:Right .AND. CanPaint(right+1,y,stopped,fillColor,border)
                right++
            ENDDO
            VAR rowOffset := y*Mode:PixelWidth
            Array.Fill(stopped,TRUE,rowOffset+left,right-left+1)
            IF pattern == NULL
                _video:FillActiveSpan(y,left,right-left+1,(BYTE)fillColor)
            ELSE
                FOR VAR x := left UPTO right
                    _video:WriteActivePixel(x,y,pattern:ColorAt(x,y))
                NEXT
            ENDIF
            IF y > _viewport:Top
                QueueAdjacentSpans(pending,left,right,y-1,stopped,fillColor,border)
            ENDIF
            IF y < _viewport:Bottom
                QueueAdjacentSpans(pending,left,right,y+1,stopped,fillColor,border)
            ENDIF
            spans++
            IF spans%16 == 0
                Checkpoint(cancellation)
            ENDIF
        ENDDO
        Changed()
    END METHOD

    PRIVATE METHOD CanPaint(x AS INT, y AS INT, stopped AS LOGIC[], fillColor AS INT, border AS INT) AS LOGIC
        VAR index := y*Mode:PixelWidth+x
        VAR existing := (INT)_video:ReadActivePixel(x,y)
        RETURN !stopped[index] .AND. existing != border .AND. existing != fillColor
    END METHOD

    PRIVATE METHOD QueueAdjacentSpans(pending AS Stack<BasicPixelPoint>, left AS INT, right AS INT, y AS INT, stopped AS LOGIC[], fillColor AS INT, border AS INT) AS VOID
        VAR x := left
        DO WHILE x <= right
            IF CanPaint(x,y,stopped,fillColor,border)
                pending:Push(BasicPixelPoint{x,y})
                DO WHILE x <= right .AND. CanPaint(x,y,stopped,fillColor,border)
                    x++
                ENDDO
            ELSE
                x++
            ENDIF
        ENDDO
    END METHOD

    PRIVATE METHOD MarkExistingTiles(stopped AS LOGIC[], pattern AS BasicPaintPattern, background AS BasicPaintPattern?, cancellation AS CancellationToken) AS VOID
        // A whole packed pixel group already matching the tile is a scan
        // boundary, unless it also matches the specified background byte/row.
        // Tile phase is anchored at the physical screen origin.
        VAR firstBlock := (_viewport:Left/pattern:Width)*pattern:Width
        FOR VAR y := _viewport:Top UPTO _viewport:Bottom
            IF y%16 == 0
                cancellation.ThrowIfCancellationRequested()
            ENDIF
            IF background != NULL .AND. pattern:MatchesBackgroundRow(y,background)
                LOOP
            ENDIF
            VAR block := firstBlock
            DO WHILE block <= _viewport:Right
                VAR matches := TRUE
                VAR last := Math.Min(Mode:PixelWidth-1,block+pattern:Width-1)
                FOR VAR x := block UPTO last
                    IF _video:ReadActivePixel(x,y) != pattern:ColorAt(x,y)
                        matches := FALSE
                        EXIT
                    ENDIF
                NEXT
                IF matches
                    VAR left := Math.Max(block,_viewport:Left)
                    VAR right := Math.Min(last,_viewport:Right)
                    Array.Fill(stopped,TRUE,y*Mode:PixelWidth+left,right-left+1)
                ENDIF
                block += pattern:Width
            ENDDO
        NEXT
    END METHOD
END CLASS
