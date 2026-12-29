USING System
USING System.Collections.Generic
USING System.Drawing
USING System.Drawing.Drawing2D
USING System.Globalization
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

// Positions are shared by drawing, hit-testing, selection and caret movement.
// Unicode text elements use measured widths, with tabs aligned to eight cells.
INTERNAL SEALED CLASS BasicSourceRowLayout
    PRIVATE INITONLY _positions AS INT[]
    PRIVATE INITONLY _offsets AS INT[]
    PRIVATE _styles := INT[]{0} AS INT[]

    INTERNAL PROPERTY Text AS STRING AUTO GET
    INTERNAL PROPERTY Count AS INT => _positions:Length-1
    INTERNAL PROPERTY Width AS INT => _offsets[_offsets:Length-1]

    INTERNAL CONSTRUCTOR(text AS STRING, cellWidth AS INT, measure AS Func<STRING,INT>)
        SELF:Text := text
        VAR elements := StringInfo.ParseCombiningCharacters(text)
        _positions := INT[]{elements:Length+1}
        _offsets := INT[]{elements:Length+1}
        Array.Copy(elements,_positions,elements:Length)
        _positions[elements:Length] := text:Length
        VAR tabWidth := cellWidth*8
        LOCAL x := 0 AS INT
        FOR VAR index := 0 UPTO Count-1
            IF text[_positions[index]] == (CHAR)9
                x += tabWidth-x%tabWidth
            ELSE
                x += measure(DisplayElement(index))
            ENDIF
            _offsets[index+1] := x
        NEXT
    END CONSTRUCTOR

    INTERNAL METHOD Position(index AS INT) AS INT
        RETURN _positions[index]
    END METHOD

    INTERNAL METHOD Offset(index AS INT) AS INT
        RETURN _offsets[index]
    END METHOD

    INTERNAL METHOD DisplayElement(index AS INT) AS STRING
        VAR start := _positions[index]
        IF Char.IsControl(Text[start]) .AND. Text[start] != (CHAR)9
            RETURN e"\u25A1"
        ENDIF
        RETURN Text:Substring(start,_positions[index+1]-start)
    END METHOD

    PRIVATE METHOD ElementAtPosition(position AS INT) AS INT
        VAR index := Array.BinarySearch(_positions,Math.Clamp(position,0,Text:Length))
        RETURN IIF(index >= 0,index,-index-2)
    END METHOD

    INTERNAL METHOD ElementAtOffset(offset AS INT) AS INT
        VAR index := Array.BinarySearch(_offsets,Math.Clamp(offset,0,Width))
        RETURN IIF(index >= 0,index,-index-2)
    END METHOD

    INTERNAL METHOD OffsetAtPosition(position AS INT) AS INT
        RETURN _offsets[ElementAtPosition(position)]
    END METHOD

    INTERNAL METHOD PositionAtOffset(offset AS INT) AS INT
        VAR index := ElementAtOffset(offset)
        IF index < Count .AND. offset-_offsets[index] >= _offsets[index+1]-offset
            index++
        ENDIF
        RETURN _positions[index]
    END METHOD

    INTERNAL METHOD Styles(document AS BasicSourceDocument) AS INT[]
        IF _styles:Length == Count
            RETURN _styles
        ENDIF
        VAR values := INT[]{Count}
        VAR spans := document:SyntaxSpans(Text)
        LOCAL spanIndex := 0 AS INT
        FOR VAR index := 0 UPTO Count-1
            VAR position := _positions[index]
            DO WHILE spanIndex < spans:Count .AND. spans[spanIndex]:Position+spans[spanIndex]:Length <= position
                spanIndex++
            ENDDO
            IF spanIndex < spans:Count .AND. spans[spanIndex]:Position <= position
                values[index] := BasicSourceTextControl.StyleFor(spans[spanIndex]:Kind)
            ENDIF
        NEXT
        _styles := values
        RETURN values
    END METHOD

    INTERNAL METHOD StyleAt(position AS INT, document AS BasicSourceDocument) AS INT
        IF position < 0 .OR. position >= Text:Length
            RETURN 0
        ENDIF
        RETURN Styles(document)[ElementAtPosition(position)]
    END METHOD
END CLASS

INTERNAL PARTIAL CLASS BasicSourceTextControl
    PRIVATE STATIC INITONLY _textFlags := TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine | TextFormatFlags.PreserveGraphicsClipping AS TextFormatFlags
    PRIVATE INITONLY _rows := List<BasicSourceRowLayout>{} AS List<BasicSourceRowLayout>
    PRIVATE _rowCache := Dictionary<STRING,BasicSourceRowLayout>{StringComparer.Ordinal} AS Dictionary<STRING,BasicSourceRowLayout>
    PRIVATE INITONLY _elementWidths := Dictionary<STRING,INT>{StringComparer.Ordinal} AS Dictionary<STRING,INT>
    PRIVATE _viewport AS Rectangle
    PRIVATE _cellWidth := 8 AS INT
    PRIVATE _rowHeight := 16 AS INT
    PRIVATE _gutterPadding := 8 AS INT
    PRIVATE _longestWidth AS INT
    PRIVATE _updatingScrollbars AS LOGIC

    INTERNAL PROPERTY FirstVisibleRow AS INT => _vertical:Value
    INTERNAL PROPERTY HorizontalOffset AS INT => _horizontal:Value
    INTERNAL PROPERTY VisibleRowCount AS INT => Math.Max(1,_viewport:Height/_rowHeight)
    INTERNAL PROPERTY TextViewport AS Rectangle => _viewport

    PRIVATE METHOD RebuildMetrics() AS VOID
        _boldFont?:Dispose()
        VAR bold := Font{SELF:Font,FontStyle.Bold}
        _boldFont := bold
        VAR measured := TextRenderer.MeasureText("M",SELF:Font,Size{Int32.MaxValue,Int32.MaxValue},_textFlags)
        VAR boldMeasured := TextRenderer.MeasureText("M",bold,Size{Int32.MaxValue,Int32.MaxValue},_textFlags)
        _cellWidth := Math.Max(1,Math.Max(measured:Width,boldMeasured:Width))
        _rowHeight := Math.Max(1,Math.Max(measured:Height,boldMeasured:Height)+2)
        _gutterPadding := Math.Max(4,SELF:DeviceDpi*8/96)
        _elementWidths:Clear()
        _rowCache:Clear()
        RebuildRows()
        LayoutScrollbars()
        EnsureCaretVisible()
        SELF:Invalidate()
    END METHOD

    PRIVATE METHOD MeasureElement(element AS STRING) AS INT
        IF element:Length == 1 .AND. element[0] >= (CHAR)32 .AND. element[0] <= (CHAR)126
            RETURN _cellWidth
        ENDIF
        IF _elementWidths:TryGetValue(element,OUT VAR width)
            RETURN width
        ENDIF
        width := Math.Max(_cellWidth,TextRenderer.MeasureText(element,SELF:Font,Size{Int32.MaxValue,Int32.MaxValue},_textFlags):Width)
        _elementWidths[element] := width
        RETURN width
    END METHOD

    // Reuse layouts for unchanged rows, including their lazily computed lexer
    // styles. Old rows fall out of the cache when their source text is edited.
    PRIVATE METHOD RebuildRows() AS VOID
        VAR cache := Dictionary<STRING,BasicSourceRowLayout>{StringComparer.Ordinal}
        _rows:Clear()
        _longestWidth := 0
        FOR VAR index := 0 UPTO _buffer:LineCount-1
            VAR rowText := _buffer:LineText(index)
            IF !cache:TryGetValue(rowText,OUT VAR layout)
                IF !_rowCache:TryGetValue(rowText,OUT layout)
                    layout := BasicSourceRowLayout{rowText,_cellWidth,SELF:MeasureElement}
                ENDIF
                cache:Add(rowText,layout)
            ENDIF
            _rows:Add(layout)
            _longestWidth := Math.Max(_longestWidth,layout:Width)
        NEXT
        _rowCache := cache
    END METHOD

    PROTECTED OVERRIDE METHOD OnFontChanged(e AS EventArgs) AS VOID
        SUPER:OnFontChanged(e)
        IF _initialized .AND. !_disposing
            RebuildMetrics()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnDpiChangedAfterParent(e AS EventArgs) AS VOID
        SUPER:OnDpiChangedAfterParent(e)
        IF _initialized .AND. !_disposing
            RebuildMetrics()
        ENDIF
    END METHOD

    PROTECTED OVERRIDE METHOD OnResize(e AS EventArgs) AS VOID
        SUPER:OnResize(e)
        IF _initialized .AND. !_disposing
            LayoutScrollbars()
            SELF:Invalidate()
        ENDIF
    END METHOD

    PRIVATE METHOD LayoutScrollbars() AS VOID
        VAR client := SELF:ClientRectangle
        VAR digits := Math.Max(5,_buffer:LineCount:ToString(CultureInfo.InvariantCulture):Length)
        VAR verticalWidth := Math.Min(client:Width,SystemInformation.VerticalScrollBarWidth)
        VAR horizontalHeight := Math.Min(client:Height,SystemInformation.HorizontalScrollBarHeight)
        VAR contentWidth := Math.Max(0,client:Width-verticalWidth)
        VAR contentHeight := Math.Max(0,client:Height-horizontalHeight)
        VAR gutterWidth := Math.Min(contentWidth,digits*_cellWidth+2*_gutterPadding)
        _viewport := Rectangle{gutterWidth,0,contentWidth-gutterWidth,contentHeight}
        _updatingScrollbars := TRUE
        TRY
            _vertical:Bounds := Rectangle{contentWidth,0,verticalWidth,contentHeight}
            _horizontal:Bounds := Rectangle{gutterWidth,contentHeight,_viewport:Width,horizontalHeight}
            ConfigureScrollbar(_vertical,_buffer:LineCount,VisibleRowCount,1)
            ConfigureScrollbar(_horizontal,_longestWidth+_cellWidth,Math.Max(1,_viewport:Width),_cellWidth)
        FINALLY
            _updatingScrollbars := FALSE
        END TRY
    END METHOD

    PRIVATE STATIC METHOD ConfigureScrollbar(bar AS ScrollBar, extent AS INT, pageSize AS INT, stepSize AS INT) AS VOID
        VAR previous := bar:Value
        bar:Minimum := 0
        bar:Maximum := Math.Max(0,extent-1)
        bar:LargeChange := Math.Max(1,Math.Min(pageSize,extent))
        bar:SmallChange := Math.Max(1,stepSize)
        bar:Value := Math.Min(previous,ScrollbarLimit(bar))
        bar:Enabled := extent > pageSize
    END METHOD

    PRIVATE STATIC METHOD ScrollbarLimit(bar AS ScrollBar) AS INT
        RETURN Math.Max(bar:Minimum,bar:Maximum-bar:LargeChange+1)
    END METHOD

    PRIVATE METHOD SetScrollPosition(row AS INT, offset AS INT) AS VOID
        _vertical:Value := Math.Clamp(row,0,ScrollbarLimit(_vertical))
        _horizontal:Value := Math.Clamp(offset,0,ScrollbarLimit(_horizontal))
    END METHOD

    PRIVATE METHOD OnScrollChanged(sender AS OBJECT?, e AS EventArgs) AS VOID
        IF !_updatingScrollbars .AND. !_disposing
            SELF:Invalidate()
        ENDIF
    END METHOD

    PRIVATE METHOD EnsureCaretVisible() AS VOID
        IF !_initialized .OR. _rows:Count == 0 .OR. _viewport:Width == 0 .OR. _viewport:Height == 0
            RETURN
        ENDIF
        VAR row := CurrentLine
        VAR first := _vertical:Value
        VAR left := _horizontal:Value
        VAR caretX := _rows[row]:OffsetAtPosition(_buffer:Caret-_buffer:LineStart(row))
        IF row < first
            first := row
        ELSEIF row >= first+VisibleRowCount
            first := row-VisibleRowCount+1
        ENDIF
        IF caretX < left
            left := caretX
        ELSEIF caretX >= left+_viewport:Width
            left := caretX-_viewport:Width+Math.Min(_cellWidth,_viewport:Width)
        ENDIF
        SetScrollPosition(first,left)
    END METHOD

    INTERNAL METHOD PositionToPoint(position AS INT) AS Point
        position := _buffer:NormalizePosition(position)
        VAR row := _buffer:LineFromPosition(position)
        VAR x := _rows[row]:OffsetAtPosition(position-_buffer:LineStart(row))
        RETURN Point{_viewport:X+x-_horizontal:Value,_viewport:Y+(row-_vertical:Value)*_rowHeight}
    END METHOD

    INTERNAL METHOD PointToPosition(location AS Point) AS INT
        VAR y := Math.Clamp(location:Y-_viewport:Y,0,Math.Max(0,_viewport:Height-1))
        VAR row := _vertical:Value+y/_rowHeight
        IF row >= _buffer:LineCount
            RETURN _buffer:TextLength
        ENDIF
        VAR offset := location:X-_viewport:X+_horizontal:Value
        RETURN _buffer:LineStart(row)+_rows[row]:PositionAtOffset(offset)
    END METHOD

    PRIVATE METHOD ColorForStyle(style AS INT) AS Color
        IF style == 0
            RETURN SELF:ForeColor
        ENDIF
        SWITCH (BasicTokenKind)(style-1)
        CASE BasicTokenKind.Keyword
            RETURN Color.FromArgb(31,76,151)
        CASE BasicTokenKind.StringLiteral
            RETURN Color.FromArgb(157,50,37)
        CASE BasicTokenKind.Comment
            RETURN Color.FromArgb(38,113,66)
        CASE BasicTokenKind.NumberLiteral
            RETURN Color.FromArgb(110,53,139)
        CASE BasicTokenKind.DataText
            RETURN Color.FromArgb(126,79,22)
        END SWITCH
        RETURN SELF:ForeColor
    END METHOD

    PROTECTED OVERRIDE METHOD OnPaint(e AS PaintEventArgs) AS VOID
        SUPER:OnPaint(e)
        e:Graphics:Clear(SELF:BackColor)
        IF !_initialized .OR. _rows:Count == 0 .OR. _viewport:Height == 0
            RETURN
        ENDIF
        USING VAR gutterBrush := SolidBrush{Color.FromArgb(242,244,247)}
        e:Graphics:FillRectangle(gutterBrush,Rectangle{0,0,_viewport:X,_viewport:Height})
        VAR first := _vertical:Value
        VAR last := Math.Min(_rows:Count-1,first+(_viewport:Height-1)/_rowHeight)
        VAR gutterState := e:Graphics:Save()
        TRY
            e:Graphics:SetClip(Rectangle{0,0,_viewport:X,_viewport:Height},CombineMode.Intersect)
            FOR VAR row := first UPTO last
                VAR y := (row-first)*_rowHeight
                TextRenderer.DrawText(e:Graphics,(row+1):ToString(CultureInfo.InvariantCulture),SELF:Font, ;
                    Rectangle{0,y,Math.Max(0,_viewport:X-_gutterPadding),_rowHeight},Color.FromArgb(100,109,119), ;
                    _textFlags | TextFormatFlags.Right | TextFormatFlags.VerticalCenter)
            NEXT
        FINALLY
            e:Graphics:Restore(gutterState)
        END TRY
        IF _viewport:Width == 0
            RETURN
        ENDIF
        VAR graphicsState := e:Graphics:Save()
        TRY
            e:Graphics:SetClip(_viewport,CombineMode.Intersect)
            USING VAR caretLineBrush := SolidBrush{Color.FromArgb(242,245,251)}
            FOR VAR row := first UPTO last
                VAR y := (row-first)*_rowHeight
                IF row == CurrentLine .AND. SELF:Focused
                    e:Graphics:FillRectangle(caretLineBrush,Rectangle{_viewport:X,y,_viewport:Width,_rowHeight})
                ENDIF
                PaintSourceRow(e:Graphics,row,y)
            NEXT
            IF SELF:Focused .AND. _caretVisible
                VAR point := PositionToPoint(CurrentPosition)
                IF _viewport:Contains(point)
                    USING VAR caretBrush := SolidBrush{SELF:ForeColor}
                    e:Graphics:FillRectangle(caretBrush,Rectangle{point:X,point:Y+1,Math.Max(1,SELF:DeviceDpi/96),Math.Max(1,_rowHeight-2)})
                ENDIF
            ENDIF
        FINALLY
            e:Graphics:Restore(graphicsState)
        END TRY
    END METHOD

    PRIVATE METHOD PaintSourceRow(graphics AS Graphics, row AS INT, y AS INT) AS VOID
        VAR layout := _rows[row]
        VAR styles := layout:Styles(_document)
        VAR start := _buffer:LineStart(row)
        VAR selectionBrush := IIF(SELF:Focused,SystemBrushes.Highlight,SystemBrushes.InactiveCaption)
        VAR selectionColor := IIF(SELF:Focused,SystemColors.HighlightText,SystemColors.InactiveCaptionText)
        VAR first := layout:ElementAtOffset(_horizontal:Value)
        FOR VAR index := first UPTO layout:Count-1
            VAR x := _viewport:X+layout:Offset(index)-_horizontal:Value
            IF x >= _viewport:Right
                EXIT
            ENDIF
            VAR width := layout:Offset(index+1)-layout:Offset(index)
            VAR selected := _buffer:HasSelection .AND. start+layout:Position(index) < SelectionEnd .AND. start+layout:Position(index+1) > SelectionStart
            IF selected
                graphics:FillRectangle(selectionBrush,Rectangle{x,y,width,_rowHeight})
            ENDIF
            VAR character := layout:Text[layout:Position(index)]
            IF character != ' ' .AND. character != (CHAR)9
                VAR glyph := layout:DisplayElement(index)
                VAR style := styles[index]
                VAR font := IIF(style == StyleFor(BasicTokenKind.Keyword),_boldFont ?? SELF:Font,SELF:Font)
                TextRenderer.DrawText(graphics,glyph,font,Point{x,y+1},IIF(selected,selectionColor,ColorForStyle(style)),_textFlags)
            ENDIF
        NEXT
        VAR lineEnd := _buffer:LineEnd(row)
        IF row+1 < _buffer:LineCount .AND. SelectionStart <= lineEnd .AND. SelectionEnd > lineEnd
            VAR x := _viewport:X+layout:Width-_horizontal:Value
            graphics:FillRectangle(selectionBrush,Rectangle{x,y,_cellWidth,_rowHeight})
        ENDIF
    END METHOD
END CLASS
