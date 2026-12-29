USING System
USING System.Runtime.InteropServices
USING System.Threading
NAMESPACE XsBasic.Desktop

// Exchange plain Unicode text through the standard Windows clipboard. The
// system takes ownership of a movable allocation after SetClipboardData.
INTERNAL STATIC CLASS BasicSourceClipboard
    PRIVATE CONST UnicodeText := 13 AS DWORD
    PRIVATE CONST MoveableZeroed := 0x42 AS DWORD

    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD OpenClipboard(owner AS IntPtr) AS LOGIC
    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD CloseClipboard() AS LOGIC
    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD EmptyClipboard() AS LOGIC
    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD IsClipboardFormatAvailable(format AS DWORD) AS LOGIC
    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD GetClipboardData(format AS DWORD) AS IntPtr
    [DllImport("user32.dll")];
    PRIVATE STATIC EXTERN METHOD SetClipboardData(format AS DWORD, data AS IntPtr) AS IntPtr
    [DllImport("kernel32.dll")];
    PRIVATE STATIC EXTERN METHOD GlobalAlloc(flags AS DWORD, size AS UIntPtr) AS IntPtr
    [DllImport("kernel32.dll")];
    PRIVATE STATIC EXTERN METHOD GlobalFree(memory AS IntPtr) AS IntPtr
    [DllImport("kernel32.dll")];
    PRIVATE STATIC EXTERN METHOD GlobalLock(memory AS IntPtr) AS IntPtr
    [DllImport("kernel32.dll")];
    PRIVATE STATIC EXTERN METHOD GlobalUnlock(memory AS IntPtr) AS LOGIC
    [DllImport("kernel32.dll")];
    PRIVATE STATIC EXTERN METHOD GlobalSize(memory AS IntPtr) AS UIntPtr

    INTERNAL STATIC METHOD HasText() AS LOGIC
        RETURN IsClipboardFormatAvailable(UnicodeText)
    END METHOD

    PRIVATE STATIC METHOD TryOpen(owner AS IntPtr) AS LOGIC
        FOR VAR attempt := 0 UPTO 5
            IF OpenClipboard(owner)
                RETURN TRUE
            ENDIF
            IF attempt < 5
                Thread.Sleep(15)
            ENDIF
        NEXT
        RETURN FALSE
    END METHOD

    INTERNAL STATIC METHOD WriteText(owner AS IntPtr, text AS STRING) AS LOGIC
        IF owner == IntPtr.Zero
            RETURN FALSE
        ENDIF
        // Prepare the entire null-terminated buffer before taking ownership
        // of the clipboard, so an allocation failure leaves old data intact.
        VAR characters := CHAR[]{text:Length+1}
        text:CopyTo(0,characters,0,text:Length)
        VAR allocation := GlobalAlloc(MoveableZeroed,UIntPtr{(UInt64)characters:Length*2})
        IF allocation == IntPtr.Zero
            RETURN FALSE
        ENDIF
        TRY
            VAR pointer := GlobalLock(allocation)
            IF pointer == IntPtr.Zero
                RETURN FALSE
            ENDIF
            TRY
                Marshal.Copy(characters,0,pointer,characters:Length)
            FINALLY
                GlobalUnlock(allocation)
            END TRY
            IF !TryOpen(owner)
                RETURN FALSE
            ENDIF
            TRY
                IF !EmptyClipboard() .OR. SetClipboardData(UnicodeText,allocation) == IntPtr.Zero
                    RETURN FALSE
                ENDIF
                allocation := IntPtr.Zero
                RETURN TRUE
            FINALLY
                CloseClipboard()
            END TRY
        FINALLY
            IF allocation != IntPtr.Zero
                GlobalFree(allocation)
            ENDIF
        END TRY
    END METHOD

    INTERNAL STATIC METHOD ReadText(owner AS IntPtr) AS STRING?
        IF !HasText() .OR. !TryOpen(owner)
            RETURN NULL
        ENDIF
        TRY
            VAR allocation := GetClipboardData(UnicodeText)
            IF allocation == IntPtr.Zero
                RETURN NULL
            ENDIF
            VAR bytes := GlobalSize(allocation):ToUInt64()
            IF bytes < 2 .OR. bytes/2 > Int32.MaxValue
                RETURN NULL
            ENDIF
            VAR pointer := GlobalLock(allocation)
            IF pointer == IntPtr.Zero
                RETURN NULL
            ENDIF
            TRY
                VAR text := Marshal.PtrToStringUni(pointer,(INT)(bytes/2)) ?? ""
                VAR terminator := text:IndexOf((CHAR)0)
                RETURN IIF(terminator >= 0,text:Substring(0,terminator),text)
            FINALLY
                GlobalUnlock(allocation)
            END TRY
        FINALLY
            CloseClipboard()
        END TRY
    END METHOD
END CLASS
