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

    INTERNAL STATIC METHOD Open(owner AS OBJECT, filename AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing) AS BasicDiskHandle
        filename := Path.GetFullPath(filename)
        Monitor.Enter(_gate)
        TRY
            LOCAL lease := NULL AS BasicDiskLease?
            FOREACH existing AS BasicDiskHandle IN _open
                IF !BasicDosFileSystem.SamePath(existing:PathName,filename)
                    LOOP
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
                lease := OpenLease(filename,mode,requestedAccess,sharing)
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

    PRIVATE STATIC METHOD OpenLease(filename AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing) AS BasicDiskLease
        VAR creation := FileMode.Open
        IF mode == BasicFileMode.Output
            creation := FileMode.Create
        ELSEIF mode == BasicFileMode.Append .OR. (mode == BasicFileMode.Random .AND. ((INT)requestedAccess & (INT)FileAccess.Write) != 0)
            creation := FileMode.OpenOrCreate
        ENDIF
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
            _lease:Stream:SetLength(length)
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
            IF IsOpen(filename)
                THROW BasicRuntimeException{55}
            ENDIF
            BasicDiskFile.WriteBytes(filename,content)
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
            _open:Remove(SELF)
            _lease:Users--
            IF _lease:Users == 0
                _lease:Stream:Dispose()
            ENDIF
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
