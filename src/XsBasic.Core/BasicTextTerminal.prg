USING System
USING System.IO
NAMESPACE XsBasic.Core

// Stream I/O and BASIC terminal operations share the session's video state.
PUBLIC SEALED CLASS BasicTextTerminal
    PRIVATE INITONLY _input AS TextReader
    PRIVATE INITONLY _output AS TextWriter
    PRIVATE INITONLY _video := BasicVideoState{} AS BasicVideoState

    PUBLIC PROPERTY ActivePage AS INT => _video:ActivePage
    PUBLIC PROPERTY VisiblePage AS INT => _video:VisiblePage
    PUBLIC PROPERTY PageCount AS INT => _video:PageCount
    PUBLIC PROPERTY Width AS INT => _video:Width
    PUBLIC PROPERTY TopRow AS INT => _video:TopRow
    PUBLIC PROPERTY BottomRow AS INT => _video:BottomRow
    PUBLIC PROPERTY Foreground AS INT => _video:Foreground
    PUBLIC PROPERTY Background AS INT => _video:Background
    PUBLIC PROPERTY Border AS INT => _video:Border
    PUBLIC PROPERTY CursorVisible AS LOGIC => _video:CursorVisible
    PUBLIC PROPERTY CursorStart AS INT => _video:CursorStart
    PUBLIC PROPERTY CursorEnd AS INT => _video:CursorEnd
    PUBLIC PROPERTY Column AS INT => _video:Column
    PUBLIC PROPERTY CursorColumn AS INT => _video:CursorColumn
    PUBLIC PROPERTY CursorRow AS INT => _video:CursorRow
    PUBLIC PROPERTY Colorburst AS INT => _video:Colorburst

    PUBLIC CONSTRUCTOR(input AS TextReader, output AS TextWriter)
        _input := input
        _output := output
    END CONSTRUCTOR

    PUBLIC METHOD ReadLine() AS STRING?
        _output:Flush()
        RETURN _input:ReadLine()
    END METHOD

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        VAR bytes := BasicText.Encode(text)
        _output:Write(text)
        _video:WriteBytes(bytes)
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _output:WriteLine()
        _video:NewLine()
    END METHOD

    PUBLIC METHOD Clear(mode AS INT) AS VOID
        _video:Clear(mode)
    END METHOD

    PUBLIC METHOD SetWidth(columns AS INT) AS VOID
        _video:SetWidth(columns)
    END METHOD

    PUBLIC METHOD SelectTextScreen(mode AS INT, colorburst AS INT, active AS INT, visible AS INT) AS VOID
        _video:SelectTextScreen(mode,colorburst,active,visible)
    END METHOD

    PUBLIC METHOD CopyPage(source AS INT, destination AS INT) AS VOID
        _video:CopyPage(source,destination)
    END METHOD

    PUBLIC METHOD VisibleScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:VisibleScreenValue(row,column,attribute)
    END METHOD

    PUBLIC METHOD Locate(row AS INT, column AS INT, visible AS INT, cursorStart AS INT, cursorEnd AS INT) AS VOID
        _video:Locate(row,column,visible,cursorStart,cursorEnd)
    END METHOD

    PUBLIC METHOD SetColor(fore AS INT, back AS INT, borderColor AS INT) AS VOID
        _video:SetColor(fore,back,borderColor)
    END METHOD

    PUBLIC METHOD SetView(first AS INT, last AS INT) AS VOID
        _video:SetView(first,last)
    END METHOD

    PUBLIC METHOD ScreenValue(row AS INT, column AS INT, attribute AS LOGIC) AS INT
        RETURN _video:ScreenValue(row,column,attribute)
    END METHOD

    PUBLIC METHOD CaptureSnapshot() AS BasicTextSnapshot
        RETURN _video:CaptureSnapshot()
    END METHOD
END CLASS
