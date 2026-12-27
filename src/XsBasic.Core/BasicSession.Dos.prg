USING System
USING System.Globalization
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteDosCommand(keyword AS STRING, parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR fileSystem := _runtime:Files:FileSystem
        IF keyword == "FILES"
            VAR filter := IIF(AtEnd(parser),"*.*",parser:Expression(1):StringValue())
            RequireEnd(parser)
            ListDosFiles(fileSystem:Files(filter,cancellation),cancellation)
            RETURN
        ENDIF
        VAR text := parser:Expression(1):StringValue()
        IF keyword == "NAME"
            parser:Require("AS")
            VAR newName := parser:Expression(1):StringValue()
            RequireEnd(parser)
            fileSystem:Rename(text,newName)
            RETURN
        ENDIF
        RequireEnd(parser)
        SWITCH keyword
        CASE "CHDIR"
            fileSystem:ChangeDirectory(text)
        CASE "MKDIR"
            fileSystem:MakeDirectory(text)
        CASE "RMDIR"
            fileSystem:RemoveDirectory(text)
        CASE "KILL"
            fileSystem:Kill(text,cancellation)
        CASE "ENVIRON"
            _runtime:DosEnvironment:SetEntry(text)
        END SWITCH
    END METHOD

    PRIVATE METHOD ListDosFiles(listing AS BasicDosListing, cancellation AS CancellationToken) AS VOID
        IF _terminal:Column != 0
            NewLine()
        ENDIF
        WriteText(listing:DirectoryName)
        NewLine()
        FOREACH entry AS BasicDosEntry IN listing:Entries
            cancellation.ThrowIfCancellationRequested()
            _terminal:WaitUntilReady(cancellation)
            VAR name := entry:Name
            VAR dot := name:IndexOf('.')
            VAR stem := IIF(dot <= 0,name,name:Substring(0,dot))
            VAR extension := IIF(dot <= 0,"",name:Substring(dot+1))
            VAR formatted := stem:PadRight(8)+IIF(extension:Length > 0,"."," ")+extension:PadRight(3)
            IF entry:IsDirectory
                formatted := name:PadRight(8)+" <DIR>"
            ENDIF
            IF _terminal:Column > 0 .AND. _terminal:Column+formatted:Length >= _terminal:Width
                NewLine()
            ENDIF
            WriteText(formatted+" ")
            IF _terminal:Column+14 >= _terminal:Width
                NewLine()
            ENDIF
        NEXT
        IF _terminal:Column != 0
            NewLine()
        ENDIF
        WriteText(listing:FreeBytes:ToString(CultureInfo.InvariantCulture)+" Bytes free")
        NewLine()
    END METHOD
END CLASS
