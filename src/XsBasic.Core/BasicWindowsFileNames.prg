USING System
USING System.IO
USING System.Runtime.InteropServices
USING System.Text
NAMESPACE XsBasic.Core

// Use the short aliases actually provided by Windows. On volumes without
// aliases an existing long host path remains available through its real name.
INTERNAL STATIC CLASS BasicWindowsFileNames
    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetLongPathNameW(pathName AS STRING, result AS StringBuilder, capacity AS DWORD) AS DWORD

    [DllImport("kernel32.dll",CharSet := CharSet.Unicode,ExactSpelling := TRUE)];
    PRIVATE STATIC EXTERN METHOD GetShortPathNameW(pathName AS STRING, result AS StringBuilder, capacity AS DWORD) AS DWORD

    INTERNAL STATIC METHOD Canonical(pathName AS STRING) AS STRING
        VAR result := Path.GetFullPath(pathName)
        IF OperatingSystem.IsWindows() .AND. (File.Exists(result) .OR. Directory.Exists(result))
            VAR buffer := StringBuilder{32768}
            VAR count := GetLongPathNameW(result,buffer,(DWORD)buffer:Capacity)
            IF count > 0 .AND. count < buffer:Capacity
                RETURN buffer:ToString()
            ENDIF
        ENDIF
        RETURN result
    END METHOD

    INTERNAL STATIC METHOD ShortName(pathName AS STRING, codePage := NULL AS BasicCodePage?) AS STRING?
        VAR name := Path.GetFileName(pathName)
        VAR dos := BasicDosName.Existing(name,codePage)
        IF dos != NULL
            RETURN dos
        ENDIF
        IF OperatingSystem.IsWindows()
            VAR buffer := StringBuilder{32768}
            VAR count := GetShortPathNameW(pathName,buffer,(DWORD)buffer:Capacity)
            IF count > 0 .AND. count < buffer:Capacity
                name := Path.GetFileName(buffer:ToString())
                RETURN BasicDosName.Existing(name,codePage)
            ENDIF
        ENDIF
        RETURN NULL
    END METHOD
END CLASS
