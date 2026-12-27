USING System
USING System.Threading
NAMESPACE XsBasic.Core

// Host-supplied DOS character devices are opened by the session's file table.
// Byte I/O and optional DOS control strings use the same owned connection.
PUBLIC INTERFACE IBasicCharacterDevice INHERIT IDisposable
    METHOD ReadByte(cancellation AS CancellationToken) AS INT
    METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
END INTERFACE

PUBLIC INTERFACE IBasicDeviceControl
    METHOD SendControl(command AS BYTE[], cancellation AS CancellationToken) AS VOID
    METHOD ReceiveControl(cancellation AS CancellationToken) AS BYTE[]
END INTERFACE

// The formatter keeps its existing device contract. A numbered-file output
// view carries the current statement's cancellation token into byte writes.
INTERNAL SEALED CLASS BasicFileOutput IMPLEMENTS IBasicOutputDevice
    PRIVATE INITONLY _file AS BasicDataFile
    PRIVATE INITONLY _cancellation AS CancellationToken

    INTERNAL CONSTRUCTOR(dataFile AS BasicDataFile, cancellation AS CancellationToken)
        _file := dataFile
        _cancellation := cancellation
    END CONSTRUCTOR

    PUBLIC PROPERTY Width AS INT => _file:Width
    PUBLIC PROPERTY Column AS INT => _file:Column

    PUBLIC METHOD WriteText(text AS STRING) AS VOID
        _file:WriteText(text,_cancellation)
    END METHOD

    PUBLIC METHOD NewLine() AS VOID
        _file:NewLine(_cancellation)
    END METHOD
END CLASS
