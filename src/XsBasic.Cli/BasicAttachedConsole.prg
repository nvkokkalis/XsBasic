USING System
USING System.IO
USING System.Runtime.InteropServices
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

    INTERNAL STATIC METHOD OpenScreen() AS BasicConsoleScreen?
        VAR handle := OpenDevice("CONOUT$",0xC0000000U)
        IF handle == NULL
            RETURN NULL
        ENDIF
        RETURN BasicConsoleScreen{handle}
    END METHOD
END CLASS
