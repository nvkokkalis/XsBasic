USING System
USING System.IO
USING System.Runtime.InteropServices
USING System.Text
USING Microsoft.Win32.SafeHandles
NAMESPACE XsBasic.Cli

// Standard handles may name redirected streams while the process still
// has a console. CONIN$ and CONOUT$ refer to that console directly.
INTERNAL STATIC CLASS BasicAttachedConsole
    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,SetLastError := TRUE,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD CreateFileW(name AS STRING, accessMask AS DWORD, shareMask AS DWORD, security AS IntPtr, creation AS DWORD, flags AS DWORD, templateHandle AS IntPtr) AS SafeFileHandle

    INTERNAL STATIC METHOD OpenDevice(name AS STRING, accessMask AS DWORD) AS SafeFileHandle?
        IF !OperatingSystem.IsWindows()
            RETURN NULL
        ENDIF
        VAR handle := CreateFileW(name,accessMask,3,IntPtr.Zero,3,0,IntPtr.Zero)
        IF handle:IsInvalid
            handle:Dispose()
            RETURN NULL
        ENDIF
        RETURN handle
    END METHOD

    INTERNAL STATIC METHOD OpenScreen() AS TextWriter?
        VAR handle := OpenDevice("CONOUT$",0x40000000U)
        IF handle == NULL
            RETURN NULL
        ENDIF
        TRY
            VAR outputEncoding := Console.OutputEncoding
            IF outputEncoding:CodePage == 65001
                outputEncoding := UTF8Encoding{FALSE}
            ENDIF
            VAR writer := StreamWriter{FileStream{handle,FileAccess.Write},outputEncoding}
            writer:AutoFlush := TRUE
            RETURN writer
        CATCH
            handle:Dispose()
            THROW
        END TRY
    END METHOD
END CLASS
