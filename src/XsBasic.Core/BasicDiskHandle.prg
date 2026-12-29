USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL ENUM BasicFileSharing
    Compatibility := -1
    DenyAll := 0
    DenyWrite := 1
    DenyRead := 2
    Shared := 3
END ENUM

INTERNAL SEALED CLASS BasicDiskLease
    INTERNAL PROPERTY Stream AS FileStream AUTO GET
    INTERNAL PROPERTY GrantedAccess AS FileAccess AUTO GET
    INTERNAL PROPERTY Users AS INT AUTO GET SET

    INTERNAL CONSTRUCTOR(stream AS FileStream, requestedAccess AS FileAccess)
        SELF:Stream := stream
        SELF:GrantedAccess := requestedAccess
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicDiskRange
    INTERNAL PROPERTY Start AS INT64 AUTO GET
    INTERNAL PROPERTY Length AS INT64 AUTO GET

    INTERNAL CONSTRUCTOR(start AS INT64, length AS INT64)
        SELF:Start := start
        SELF:Length := length
    END CONSTRUCTOR

    INTERNAL METHOD Overlaps(otherStart AS INT64, otherLength AS INT64) AS LOGIC
        RETURN otherLength > 0 .AND. otherStart < Start+Length .AND. Start < otherStart+otherLength
    END METHOD
END CLASS

// Numbered opens have independent positions. Compatibility-mode INPUT and
// RANDOM opens in one interpreter can share an exclusive OS handle. Explicit
// sharing modes use independent handles with matching Windows share flags.
INTERNAL SEALED CLASS BasicDiskHandle IMPLEMENTS IDisposable
    PRIVATE STATIC INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE STATIC INITONLY _open := List<BasicDiskHandle>{} AS List<BasicDiskHandle>
    PRIVATE INITONLY _owner AS OBJECT
    PRIVATE INITONLY _lease AS BasicDiskLease
    PRIVATE INITONLY _sharing AS BasicFileSharing
    PRIVATE INITONLY _mode AS BasicFileMode
    PRIVATE INITONLY _ranges := List<BasicDiskRange>{} AS List<BasicDiskRange>
    PRIVATE _closed AS LOGIC
    INTERNAL PROPERTY PathName AS STRING AUTO GET
    INTERNAL PROPERTY GrantedAccess AS FileAccess AUTO GET

    PRIVATE CONSTRUCTOR(owner AS OBJECT, filename AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing, lease AS BasicDiskLease)
        _owner := owner
        PathName := filename
        _mode := mode
        SELF:GrantedAccess := requestedAccess
        _sharing := sharing
        _lease := lease
        lease:Users++
    END CONSTRUCTOR

    INTERNAL STATIC METHOD Open(owner AS OBJECT, filename AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing, creationOverride := NULL AS FileMode?) AS BasicDiskHandle
        filename := BasicWindowsFileNames.Canonical(filename)
        Monitor.Enter(_gate)
        TRY
            LOCAL lease := NULL AS BasicDiskLease?
            FOREACH existing AS BasicDiskHandle IN _open
                IF !BasicDosFileSystem.SamePath(existing:PathName,filename)
                    LOOP
                ENDIF
                IF mode == BasicFileMode.Output .AND. existing:_ranges:Count > 0
                    THROW BasicRuntimeException{70}
                ENDIF
                IF sharing == BasicFileSharing.Compatibility .AND. existing:_sharing == BasicFileSharing.Compatibility .AND. Object.ReferenceEquals(owner,existing:_owner)
                    IF !CompatibleMode(mode) .OR. !CompatibleMode(existing:_mode)
                        THROW BasicRuntimeException{55}
                    ENDIF
                    IF ((INT)existing:_lease:GrantedAccess & (INT)requestedAccess) != (INT)requestedAccess
                        THROW BasicRuntimeException{70}
                    ENDIF
                    lease := existing:_lease
                ELSEIF sharing == BasicFileSharing.Compatibility .OR. existing:_sharing == BasicFileSharing.Compatibility .OR. ((INT)sharing & (INT)existing:GrantedAccess) != (INT)existing:GrantedAccess .OR. ((INT)existing:_sharing & (INT)requestedAccess) != (INT)requestedAccess
                    THROW BasicRuntimeException{70}
                ENDIF
            NEXT
            IF lease == NULL
                lease := OpenLease(filename,mode,requestedAccess,sharing,creationOverride)
            ENDIF
            VAR result := BasicDiskHandle{owner,filename,mode,requestedAccess,sharing,lease}
            _open:Add(result)
            RETURN result
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD CompatibleMode(mode AS BasicFileMode) AS LOGIC
        RETURN mode == BasicFileMode.@@Input .OR. mode == BasicFileMode.Random
    END METHOD

    PRIVATE STATIC METHOD OpenLease(filename AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing, creationOverride AS FileMode?) AS BasicDiskLease
        VAR creation := FileMode.Open
        IF mode == BasicFileMode.Output
            creation := FileMode.Create
        ELSEIF mode == BasicFileMode.Append .OR. (mode == BasicFileMode.Random .AND. ((INT)requestedAccess & (INT)FileAccess.Write) != 0)
            creation := FileMode.OpenOrCreate
        ENDIF
        creation := creationOverride ?? creation
        VAR flags := IIF(sharing == BasicFileSharing.Compatibility,FileShare.None,(FileShare)(INT)sharing)
        IF sharing == BasicFileSharing.Compatibility .AND. CompatibleMode(mode) .AND. requestedAccess != FileAccess.ReadWrite
            TRY
                RETURN BasicDiskLease{FileStream{filename,creation,FileAccess.ReadWrite,flags,1},FileAccess.ReadWrite}
            CATCH AS UnauthorizedAccessException
                // A read-only disk file can still be opened for input.
                NOP
            END TRY
        ENDIF
        RETURN BasicDiskLease{FileStream{filename,creation,requestedAccess,flags,1},requestedAccess}
    END METHOD

    INTERNAL METHOD ReadAt(position AS INT64, buffer AS BYTE[], offset AS INT, count AS INT) AS INT
        Monitor.Enter(_gate)
        TRY
            RequireUnlocked(position,count,FALSE)
            _lease:Stream:Position := position
            VAR total := 0
            DO WHILE total < count
                VAR amount := _lease:Stream:Read(buffer,offset+total,count-total)
                IF amount == 0
                    EXIT
                ENDIF
                total += amount
            ENDDO
            RETURN total
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD WriteAt(position AS INT64, buffer AS BYTE[], offset AS INT, count AS INT) AS VOID
        Monitor.Enter(_gate)
        TRY
            RequireUnlocked(position,count,FALSE)
            _lease:Stream:Position := position
            _lease:Stream:Write(buffer,offset,count)
            _lease:Stream:Flush()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL PROPERTY Length AS INT64
        GET
            Monitor.Enter(_gate)
            TRY
                RETURN _lease:Stream:Length
            FINALLY
                Monitor.Exit(_gate)
            END TRY
        END GET
    END PROPERTY

    INTERNAL METHOD SetLength(length AS INT64) AS VOID
        Monitor.Enter(_gate)
        TRY
            IF length < _lease:Stream:Length
                RequireUnlocked(length,_lease:Stream:Length-length,FALSE)
            ENDIF
            _lease:Stream:SetLength(length)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    // Windows sees one handle for compatible default opens. Check locks
    // between those BASIC file numbers as well as native process locks.
    PRIVATE METHOD RequireUnlocked(start AS INT64, length AS INT64, includeSelf AS LOGIC) AS VOID
        FOREACH existing AS BasicDiskHandle IN _open
            IF (!includeSelf .AND. Object.ReferenceEquals(existing,SELF)) .OR. !BasicDosFileSystem.SamePath(existing:PathName,PathName)
                LOOP
            ENDIF
            IF existing:_ranges:Exists({ item => item:Overlaps(start,length) })
                THROW IOException{"File range is locked.",33}
            ENDIF
        NEXT
    END METHOD

    INTERNAL METHOD SetLock(locking AS LOGIC, start AS INT64, length AS INT64) AS VOID
        Monitor.Enter(_gate)
        TRY
            IF locking
                RequireUnlocked(start,length,TRUE)
                IF OperatingSystem.IsWindows()
                    _lease:Stream:Lock(start,length)
                ENDIF
                _ranges:Add(BasicDiskRange{start,length})
            ELSE
                VAR index := _ranges:FindIndex({ item => item:Start == start .AND. item:Length == length })
                IF index < 0
                    THROW IOException{"File range is not locked by this file number.",33}
                ENDIF
                IF OperatingSystem.IsWindows()
                    _lease:Stream:Unlock(start,length)
                ENDIF
                _ranges:RemoveAt(index)
            ENDIF
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL STATIC METHOD IsOpen(filename AS STRING) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            RETURN _open:Exists({ item => BasicDosFileSystem.SamePath(item:PathName,filename) })
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL STATIC METHOD WriteProgram(filename AS STRING, content AS BYTE[]) AS VOID
        Monitor.Enter(_gate)
        TRY
            filename := BasicWindowsFileNames.Canonical(filename)
            IF IsOpen(filename)
                THROW BasicRuntimeException{55}
            ENDIF
            BasicDiskFile.WriteBytes(filename,content)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL STATIC METHOD DeleteFiles(filenames AS IEnumerable<STRING>, cancellation AS CancellationToken) AS VOID
        Monitor.Enter(_gate)
        TRY
            // Check every canonical match for an open BASIC file before
            // deleting the first one. Hold the lease gate across both passes.
            VAR paths := List<STRING>{}
            FOREACH filename AS STRING IN filenames
                cancellation.ThrowIfCancellationRequested()
                VAR canonical := BasicWindowsFileNames.Canonical(filename)
                IF IsOpen(canonical)
                    THROW BasicRuntimeException{55}
                ENDIF
                paths:Add(canonical)
            NEXT
            FOREACH filename AS STRING IN paths
                cancellation.ThrowIfCancellationRequested()
                IF !File.Exists(filename)
                    THROW FileNotFoundException{"File not found",filename}
                ENDIF
                IF (File.GetAttributes(filename) & (FileAttributes.Hidden | FileAttributes.System | FileAttributes.ReadOnly)) != 0
                    THROW UnauthorizedAccessException{"File is protected by its DOS attributes."}
                ENDIF
                File.Delete(filename)
            NEXT
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL STATIC METHOD RenameFile(oldName AS STRING, newName AS STRING) AS VOID
        Monitor.Enter(_gate)
        TRY
            oldName := BasicWindowsFileNames.Canonical(oldName)
            newName := BasicWindowsFileNames.Canonical(newName)
            IF IsOpen(oldName) .OR. IsOpen(newName)
                THROW BasicRuntimeException{55}
            ENDIF
            IF !File.Exists(oldName)
                THROW FileNotFoundException{"File not found",oldName}
            ENDIF
            IF (File.GetAttributes(oldName) & (FileAttributes.Hidden | FileAttributes.System)) != 0
                THROW UnauthorizedAccessException{"File is protected by its DOS attributes."}
            ENDIF
            File.Move(oldName,newName,FALSE)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        Monitor.Enter(_gate)
        TRY
            IF _closed
                RETURN
            ENDIF
            _closed := TRUE
            LOCAL failure := NULL AS IOException?
            IF OperatingSystem.IsWindows()
                FOREACH range AS BasicDiskRange IN _ranges
                    TRY
                        _lease:Stream:Unlock(range:Start,range:Length)
                    CATCH ex AS IOException
                        failure := failure ?? ex
                    END TRY
                NEXT
            ENDIF
            _ranges:Clear()
            _open:Remove(SELF)
            _lease:Users--
            IF _lease:Users == 0
                _lease:Stream:Dispose()
            ENDIF
            IF failure != NULL
                THROW failure
            ENDIF
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
