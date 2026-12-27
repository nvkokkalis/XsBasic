USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicDosEntry
    INTERNAL PROPERTY Name AS STRING AUTO GET
    INTERNAL PROPERTY HostPath AS STRING AUTO GET
    INTERNAL PROPERTY IsDirectory AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(name AS STRING, hostPath AS STRING, isDirectory AS LOGIC)
        SELF:Name := name
        SELF:HostPath := hostPath
        SELF:IsDirectory := isDirectory
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicDosListing
    INTERNAL PROPERTY DirectoryName AS STRING AUTO GET
    INTERNAL PROPERTY Entries AS List<BasicDosEntry> AUTO GET
    INTERNAL PROPERTY FreeBytes AS INT64 AUTO GET

    INTERNAL CONSTRUCTOR(directoryName AS STRING, entries AS List<BasicDosEntry>, freeBytes AS INT64)
        SELF:DirectoryName := directoryName
        SELF:Entries := entries
        SELF:FreeBytes := freeBytes
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED PARTIAL CLASS BasicDosFileSystem
    INTERNAL METHOD ChangeDirectory(text AS STRING) AS VOID
        VAR spec := ResolveDirectory(text)
        VAR drive := GetDrive(spec:Drive)
        VAR relative := Path.GetRelativePath(drive:Root,spec:HostPath)
        IF Path.IsPathRooted(relative) .OR. relative == ".." .OR. relative:StartsWith(".."+Path.DirectorySeparatorChar:ToString(),StringComparison.Ordinal)
            THROW _errors:Record(76,3,8,4)
        ENDIF
        drive:Current := spec:HostPath
        _errors:Clear()
    END METHOD

    INTERNAL METHOD MakeDirectory(text AS STRING) AS VOID
        VAR spec := ResolveDirectoryName(text)
        IF Directory.Exists(spec:HostPath) .OR. File.Exists(spec:HostPath)
            THROW _errors:Record(75,5,3,4)
        ENDIF
        IF !Directory.Exists(Path.GetDirectoryName(spec:HostPath))
            THROW _errors:Record(76,3,8,4)
        ENDIF
        Directory.CreateDirectory(spec:HostPath)
        _errors:Clear()
    END METHOD

    INTERNAL METHOD RemoveDirectory(text AS STRING) AS VOID
        VAR spec := ResolveDirectory(text)
        FOREACH drive AS BasicDosDrive IN _drives:Values
            IF SamePath(spec:HostPath,drive:Root) .OR. SamePath(spec:HostPath,drive:Current)
                THROW _errors:Record(75,16,7,4)
            ENDIF
        NEXT
        IF Directory.EnumerateFileSystemEntries(spec:HostPath):Any()
            THROW _errors:Record(75,5,3,4)
        ENDIF
        Directory.Delete(spec:HostPath,FALSE)
        _errors:Clear()
    END METHOD

    PRIVATE METHOD ResolveDirectoryName(text AS STRING) AS BasicFileSpec
        IF DeviceName(text:Trim(),BasicFileMode.Output) != BasicFileDevice.Disk
            THROW BasicRuntimeException{64}
        ENDIF
        RETURN ResolvePath(text,FALSE,TRUE)
    END METHOD

    PRIVATE METHOD ResolveDirectory(text AS STRING) AS BasicFileSpec
        VAR spec := ResolveDirectoryName(text)
        IF !Directory.Exists(spec:HostPath)
            THROW _errors:Record(76,3,8,4)
        ENDIF
        RETURN spec
    END METHOD

    INTERNAL METHOD Rename(oldName AS STRING, newName AS STRING) AS VOID
        VAR source := Resolve(oldName,BasicFileMode.@@Input)
        VAR destination := Resolve(newName,BasicFileMode.Output)
        IF source:Device != BasicFileDevice.Disk .OR. destination:Device != BasicFileDevice.Disk
            THROW BasicRuntimeException{64}
        ENDIF
        IF source:Drive != destination:Drive .OR. !SamePath(Path.GetPathRoot(source:HostPath),Path.GetPathRoot(destination:HostPath))
            THROW _errors:Record(74,17,7,4)
        ENDIF
        IF BasicDiskHandle.IsOpen(source:HostPath) .OR. BasicDiskHandle.IsOpen(destination:HostPath)
            THROW BasicRuntimeException{55}
        ENDIF
        IF !File.Exists(source:HostPath)
            THROW _errors:Record(53,2,8,4)
        ENDIF
        IF File.Exists(destination:HostPath) .OR. Directory.Exists(destination:HostPath)
            THROW _errors:Record(58,80,12,4)
        ENDIF
        VAR parent := Path.GetDirectoryName(destination:HostPath)
        VAR name := DosName(Path.GetFileName(destination:HostPath))
        IF name == NULL
            THROW BasicRuntimeException{64}
        ENDIF
        IF !Directory.Exists(parent)
            THROW _errors:Record(76,3,8,4)
        ENDIF
        BasicDiskHandle.RenameFile(source:HostPath,Path.Combine(parent,name))
        _errors:Clear()
    END METHOD

    INTERNAL METHOD Kill(filter AS STRING, cancellation AS CancellationToken) AS VOID
        VAR entries := FindEntries(filter,FALSE,cancellation,OUT NULL)
        FOREACH entry AS BasicDosEntry IN entries
            cancellation.ThrowIfCancellationRequested()
            BasicDiskHandle.DeleteFile(entry:HostPath)
        NEXT
        _errors:Clear()
    END METHOD

    INTERNAL METHOD Files(filter AS STRING, cancellation AS CancellationToken) AS BasicDosListing
        VAR entries := FindEntries(filter,TRUE,cancellation,OUT VAR folder)
        VAR freeBytes := DriveInfo{Path.GetPathRoot(folder:HostPath)}:AvailableFreeSpace
        VAR drive := GetDrive(folder:Drive)
        VAR relative := Path.GetRelativePath(drive:Root,folder:HostPath)
        VAR name := folder:Drive:ToString()+":\"+IIF(relative == ".","",relative:Replace('/',(CHAR)92):ToUpperInvariant())
        _errors:Clear()
        RETURN BasicDosListing{name,entries,freeBytes}
    END METHOD

    PRIVATE METHOD FindEntries(filter AS STRING, includeDirectories AS LOGIC, cancellation AS CancellationToken, folder OUT BasicFileSpec) AS List<BasicDosEntry>
        filter := filter:Trim()
        IF filter:Length == 0
            THROW BasicRuntimeException{64}
        ENDIF
        VAR separator := Math.Max(filter:LastIndexOf((CHAR)92),filter:LastIndexOf('/'))
        IF separator < 0 .AND. filter:Length >= 2 .AND. filter[1] == ':'
            separator := 1
        ENDIF
        VAR directoryName := IIF(separator < 0,".",filter:Substring(0,separator+1))
        VAR patternText := filter:Substring(separator+1):ToUpperInvariant()
        IF patternText:Length == 0
            IF !includeDirectories
                THROW BasicRuntimeException{64}
            ENDIF
            patternText := "*.*"
        ENDIF
        folder := ResolveDirectory(directoryName)
        VAR entries := List<BasicDosEntry>{}
        VAR wildcard := patternText:Contains('*') .OR. patternText:Contains('?')
        IF !wildcard .AND. patternText != "." .AND. patternText != ".."
            VAR exact := Resolve(filter,BasicFileMode.@@Input)
            IF exact:Device != BasicFileDevice.Disk
                THROW BasicRuntimeException{64}
            ENDIF
            IF File.Exists(exact:HostPath) .OR. (includeDirectories .AND. Directory.Exists(exact:HostPath))
                VAR name := BasicWindowsFileNames.ShortName(exact:HostPath) ?? Path.GetFileName(exact:HostPath):ToUpperInvariant()
                entries:Add(BasicDosEntry{name,exact:HostPath,Directory.Exists(exact:HostPath)})
                RETURN entries
            ENDIF
        ENDIF
        VAR parts := patternText:Split('.')
        IF patternText != "." .AND. patternText != ".." .AND. parts:Length > 2
            THROW BasicRuntimeException{64}
        ENDIF
        FOREACH character AS CHAR IN patternText
            IF character < ' ' .OR. character > '~' .OR. e"\"+,/:;<=>\\[]|":Contains(character)
                THROW BasicRuntimeException{64}
            ENDIF
        NEXT
        IF includeDirectories .AND. !SamePath(folder:HostPath,GetDrive(folder:Drive):Root)
            IF patternText == "*.*" .OR. patternText == "."
                entries:Add(BasicDosEntry{".",folder:HostPath,TRUE})
            ENDIF
            IF patternText == "*.*" .OR. patternText == ".."
                entries:Add(BasicDosEntry{"..",Path.GetDirectoryName(folder:HostPath) ?? folder:HostPath,TRUE})
            ENDIF
        ENDIF
        FOREACH pathName AS STRING IN Directory.EnumerateFileSystemEntries(folder:HostPath)
            cancellation.ThrowIfCancellationRequested()
            VAR attributes := File.GetAttributes(pathName)
            IF (attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0
                LOOP
            ENDIF
            VAR isDirectory := (attributes & FileAttributes.Directory) != 0
            IF isDirectory .AND. !includeDirectories
                LOOP
            ENDIF
            VAR name := BasicWindowsFileNames.ShortName(pathName)
            IF name != NULL .AND. MatchesName(patternText,name)
                entries:Add(BasicDosEntry{name,BasicWindowsFileNames.Canonical(pathName),isDirectory})
            ENDIF
        NEXT
        IF entries:Count == 0
            THROW _errors:Record(53,2,8,4)
        ENDIF
        entries:Sort({ left,right => StringComparer.OrdinalIgnoreCase:Compare(left:Name,right:Name) })
        RETURN entries
    END METHOD

    PRIVATE STATIC METHOD MatchesName(patternText AS STRING, name AS STRING) AS LOGIC
        VAR patternParts := patternText:Split('.')
        VAR nameParts := name:Split('.')
        RETURN MatchesPart(patternParts[0],nameParts[0]) .AND. MatchesPart(IIF(patternParts:Length > 1,patternParts[1],""),IIF(nameParts:Length > 1,nameParts[1],""))
    END METHOD

    // Match each DOS name component independently. Stars can match zero or
    // more characters, and cannot span the directory or extension separator.
    PRIVATE STATIC METHOD MatchesPart(patternText AS STRING, name AS STRING) AS LOGIC
        VAR patternIndex := 0
        VAR nameIndex := 0
        VAR star := -1
        VAR retry := 0
        DO WHILE nameIndex < name:Length
            IF patternIndex < patternText:Length .AND. (patternText[patternIndex] == '?' .OR. patternText[patternIndex] == name[nameIndex])
                patternIndex++
                nameIndex++
            ELSEIF patternIndex < patternText:Length .AND. patternText[patternIndex] == '*'
                star := patternIndex
                patternIndex++
                retry := nameIndex
            ELSEIF star >= 0
                patternIndex := star+1
                retry++
                nameIndex := retry
            ELSE
                RETURN FALSE
            ENDIF
        ENDDO
        DO WHILE patternIndex < patternText:Length .AND. patternText[patternIndex] == '*'
            patternIndex++
        ENDDO
        RETURN patternIndex == patternText:Length
    END METHOD
END CLASS
