USING System
USING System.IO
USING System.Runtime.InteropServices
USING System.Text
USING Microsoft.Win32.SafeHandles
NAMESPACE XsBasic.Cli

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicConsoleCoordinate
    PUBLIC X AS SHORT
    PUBLIC Y AS SHORT
END STRUCT

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicConsoleBufferInfo
    PUBLIC Size AS BasicConsoleCoordinate
    PUBLIC Cursor AS BasicConsoleCoordinate
    PUBLIC Attributes AS WORD
    PUBLIC WindowLeft AS SHORT
    PUBLIC WindowTop AS SHORT
    PUBLIC WindowRight AS SHORT
    PUBLIC WindowBottom AS SHORT
    PUBLIC MaximumSize AS BasicConsoleCoordinate
END STRUCT

// Use the attached console handle even when STDOUT names a file or pipe.
// The wide-character API displays the selected code page's Unicode glyphs.
INTERNAL SEALED CLASS BasicConsoleScreen INHERIT TextWriter
    PRIVATE INITONLY _handle AS SafeFileHandle
    PUBLIC OVERRIDE PROPERTY Encoding AS Encoding => Encoding.Unicode

    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetConsoleScreenBufferInfo(handle AS SafeFileHandle, info OUT BasicConsoleBufferInfo) AS LOGIC
    [DllImport("kernel32.dll",SetLastError := TRUE)];
    PRIVATE STATIC EXTERN METHOD SetConsoleCursorPosition(handle AS SafeFileHandle, position AS BasicConsoleCoordinate) AS LOGIC
    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,SetLastError := TRUE,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD WriteConsoleW(handle AS SafeFileHandle, text AS STRING, count AS DWORD, written OUT DWORD, reserved AS IntPtr) AS LOGIC

    INTERNAL CONSTRUCTOR(handle AS SafeFileHandle)
        _handle := handle
    END CONSTRUCTOR

    INTERNAL METHOD BufferInfo() AS BasicConsoleBufferInfo
        IF !GetConsoleScreenBufferInfo(_handle,OUT VAR info)
            THROW IOException{"Cannot query the attached console screen."}
        ENDIF
        RETURN info
    END METHOD

    INTERNAL METHOD PositionCursor(position AS INT) AS VOID
        VAR info := BufferInfo()
        VAR coordinate := BasicConsoleCoordinate{}
        coordinate:X := (SHORT)(position%info:Size:X)
        coordinate:Y := (SHORT)Math.Clamp(position/info:Size:X,0,info:Size:Y-1)
        IF !SetConsoleCursorPosition(_handle,coordinate)
            THROW IOException{"Cannot position the attached console cursor."}
        ENDIF
    END METHOD

    PUBLIC OVERRIDE METHOD Write(text AS STRING?) AS VOID
        IF !String.IsNullOrEmpty(text)
            IF !WriteConsoleW(_handle,text,(DWORD)text:Length,OUT VAR written,IntPtr.Zero) .OR. written != (DWORD)text:Length
                THROW IOException{"Cannot write to the attached console screen."}
            ENDIF
        ENDIF
    END METHOD

    PUBLIC OVERRIDE METHOD Write(character AS CHAR) AS VOID
        Write(character:ToString())
    END METHOD

    PUBLIC OVERRIDE METHOD WriteLine() AS VOID
        Write(NewLine)
    END METHOD

    PROTECT OVERRIDE METHOD Dispose(disposing AS LOGIC) AS VOID
        IF disposing
            _handle:Dispose()
        ENDIF
        SUPER:Dispose(disposing)
    END METHOD
END CLASS
