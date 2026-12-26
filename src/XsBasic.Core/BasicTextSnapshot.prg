USING System
USING System.Collections.Immutable
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicTextSnapshot
    PUBLIC PROPERTY Columns AS INT AUTO GET
    PUBLIC PROPERTY Rows AS INT AUTO GET := 25
    PUBLIC PROPERTY ActivePage AS INT AUTO GET
    PUBLIC PROPERTY VisiblePage AS INT AUTO GET
    PUBLIC PROPERTY Characters AS ImmutableArray<BYTE> AUTO GET
    PUBLIC PROPERTY Attributes AS ImmutableArray<BYTE> AUTO GET
    PUBLIC PROPERTY CursorRow AS INT AUTO GET
    PUBLIC PROPERTY CursorColumn AS INT AUTO GET
    PUBLIC PROPERTY CursorVisible AS LOGIC AUTO GET
    PUBLIC PROPERTY CursorStart AS INT AUTO GET
    PUBLIC PROPERTY CursorEnd AS INT AUTO GET
    PUBLIC PROPERTY Border AS INT AUTO GET

    INTERNAL CONSTRUCTOR(columns AS INT, active AS INT, visible AS INT, characters AS BYTE[], attributes AS BYTE[], row AS INT, column AS INT, cursorVisible AS LOGIC, cursorStart AS INT, cursorEnd AS INT, border AS INT)
        SELF:Columns := columns
        SELF:ActivePage := active
        SELF:VisiblePage := visible
        SELF:Characters := ImmutableArray.CreateRange<BYTE>(characters)
        SELF:Attributes := ImmutableArray.CreateRange<BYTE>(attributes)
        SELF:CursorRow := row
        SELF:CursorColumn := column
        SELF:CursorVisible := cursorVisible
        SELF:CursorStart := cursorStart
        SELF:CursorEnd := cursorEnd
        SELF:Border := border
    END CONSTRUCTOR
END CLASS
