NAMESPACE XsBasic.Core

// Formatting depends only on the destination's printable width and column.
PUBLIC INTERFACE IBasicOutputDevice
    PROPERTY Width AS INT GET
    PROPERTY Column AS INT GET
    METHOD WriteText(text AS STRING) AS VOID
    METHOD NewLine() AS VOID
END INTERFACE
