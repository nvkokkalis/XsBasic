USING System
USING System.ComponentModel
USING System.Globalization
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteDosCommand(keyword AS STRING, parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        VAR fileSystem := _runtime:Files:FileSystem
        IF keyword == "SHELL"
            ExecuteShell(parser,cancellation)
            RETURN
        ENDIF
        IF keyword == "FILES"
            VAR filter := IIF(AtEnd(parser),"*.*",parser:Expression(1):StringValue())
            RequireEnd(parser)
            ListDosFiles(fileSystem:Files(filter,cancellation),cancellation)
            RETURN
        ENDIF
        VAR text := parser:Expression(1):StringValue()
        IF keyword == "NAME"
            // GIODSK NAME searches the old file and checks for open handles
            // before scanning AS and the new name. The rename precedes EOS.
            VAR source := fileSystem:ResolveRenameSource(text)
            parser:Require("AS")
            VAR newName := parser:Expression(1):StringValue()
            fileSystem:Rename(source,newName)
            RequireEnd(parser)
            RETURN
        ENDIF
        IF keyword == "KILL"
            // KILL returns to the statement dispatcher after deletion, so
            // malformed trailing tokens can report error 2 after success.
            fileSystem:Kill(text,cancellation)
            RequireEnd(parser)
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
        CASE "ENVIRON"
            _runtime:DosEnvironment:SetEntry(text)
        END SWITCH
    END METHOD

    PRIVATE METHOD ExecuteShell(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        LOCAL command := NULL AS STRING?
        IF !AtEnd(parser)
            command := parser:Expression(1):StringValue()
            IF command:Contains((CHAR)0)
                THROW BasicRuntimeException{5}
            ENDIF
        ENDIF
        RequireEnd(parser)
        VAR shellService := _variables:Memory:Options:ShellService
        IF shellService == NULL
            THROW BasicRuntimeException{5}
        ENDIF
        VAR fileSystem := _runtime:Files:FileSystem
        _runtime:DosErrors:BeginDisk(fileSystem:DefaultDrive)
        TRY
            VAR exitCode := shellService:Run(command,fileSystem:CurrentDirectory,_runtime:DosEnvironment:ChildEnvironment(),_terminal,cancellation)
            IF command != NULL .AND. exitCode == 9009
                THROW _runtime:DosErrors:Record(53,2,8,4)
            ENDIF
            _runtime:DosErrors:Clear()
        CATCH ex AS Win32Exception
            THROW FileError(IOException{ex:Message,ex:NativeErrorCode})
        END TRY
    END METHOD

    PRIVATE METHOD ListDosFiles(listing AS BasicDosListing, cancellation AS CancellationToken) AS VOID
        VAR device := _terminal:StandardOutput
        IF device:Column != 0
            NewLine()
        ENDIF
        WriteText(BasicText.Decode(BasicText.EncodeHostText(listing:DirectoryName)))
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
            IF device:Column > 0 .AND. device:Width != 255 .AND. device:Column+formatted:Length >= device:Width
                NewLine()
            ENDIF
            WriteText(BasicText.Decode(BasicText.EncodeHostText(formatted))+" ")
            IF device:Width != 255 .AND. device:Column+14 >= device:Width
                NewLine()
            ENDIF
        NEXT
        IF device:Column != 0
            NewLine()
        ENDIF
        WriteText(listing:FreeBytes:ToString(CultureInfo.InvariantCulture)+" Bytes free")
        NewLine()
    END METHOD
END CLASS
