USING System
USING System.Threading
NAMESPACE XsBasic.Core

// One interpreter worker publishes frames; any host thread can read the latest.
PUBLIC SEALED CLASS BasicDisplayPublisher
    PRIVATE INITONLY _clock AS TimeProvider
    PRIVATE _latest AS BasicDisplaySnapshot?
    PRIVATE _lastPublication AS INT64
    PRIVATE STATIC INITONLY _interval := TimeSpan.FromMilliseconds(1000.0/30.0) AS TimeSpan

    PUBLIC CONSTRUCTOR()
        SELF(TimeProvider.System)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(clock AS TimeProvider)
        _clock := clock
    END CONSTRUCTOR

    PUBLIC PROPERTY Latest AS BasicDisplaySnapshot?
        GET
            RETURN Interlocked.CompareExchange<BasicDisplaySnapshot>(REF _latest,NULL,NULL)
        END GET
    END PROPERTY

    INTERNAL METHOD Publish(video AS BasicVideoState, force AS LOGIC) AS VOID
        VAR previous := Latest
        IF previous != NULL .AND. previous:Revision == video:Revision
            RETURN
        ENDIF
        VAR now := _clock:GetTimestamp()
        IF !force .AND. previous != NULL .AND. _clock:GetElapsedTime(_lastPublication,now) < _interval
            RETURN
        ENDIF
        VAR frame := video:CaptureDisplaySnapshot()
        Interlocked.Exchange<BasicDisplaySnapshot>(REF _latest,frame)
        _lastPublication := now
    END METHOD
END CLASS
