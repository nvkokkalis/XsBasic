USING System
USING System.IO
NAMESPACE XsBasic.Core

INTERNAL STATIC CLASS BasicDiskFile
    PUBLIC STATIC METHOD WriteBytes(filename AS STRING, bytes AS BYTE[]) AS VOID
        // Complete the representation before replacing the target file.
        VAR destination := Path.GetFullPath(filename)
        VAR temporary := Path.Combine(Path.GetDirectoryName(destination) ?? "",".xsbasic-"+Guid.NewGuid():ToString("N")+".tmp")
        TRY
            File.WriteAllBytes(temporary,bytes)
            File.Move(temporary,destination,TRUE)
        FINALLY
            IF File.Exists(temporary)
                File.Delete(temporary)
            ENDIF
        END TRY
    END METHOD
END CLASS
