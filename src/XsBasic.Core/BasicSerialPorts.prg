USING System
USING System.Threading
NAMESPACE XsBasic.Core

// The open file owns the connection, while the port table remembers default
// widths and exposes live status to event trapping and guest ports.
INTERNAL SEALED CLASS BasicSerialPorts
    PRIVATE INITONLY _options AS BasicPeripheralOptions
    PRIVATE INITONLY _errors AS BasicDosErrors
    PRIVATE INITONLY _connections := BasicSerialConnection[]{2} AS BasicSerialConnection[]
    PRIVATE INITONLY _widths := <INT>{255,255} AS INT[]

    INTERNAL CONSTRUCTOR(options AS BasicPeripheralOptions, errors AS BasicDosErrors)
        _options := options
        _errors := errors
    END CONSTRUCTOR

    INTERNAL METHOD Open(number AS INT, settingsText AS STRING) AS BasicSerialConnection
        IF _connections[number-1] != NULL
            THROW BasicRuntimeException{55}
        ENDIF
        TRY
            IF _options:SerialBufferSize == 0 .OR. !_options:SerialEndpoints:TryGetValue(number,OUT VAR factory)
                THROW BasicRuntimeException{68}
            ENDIF
            VAR settings := BasicSerialSettings.Parse(settingsText)
            VAR endpoint := factory:Invoke(settings,_options:SerialBufferSize)
            VAR connection := BasicSerialConnection{SELF,number,settings,endpoint,_options:SerialBufferSize,_errors}
            _connections[number-1] := connection
            RETURN connection
        CATCH ex AS BasicRuntimeException
            THROW _errors:SerialFailure(number,ex)
        END TRY
    END METHOD

    INTERNAL METHOD Release(number AS INT) AS VOID
        _connections[number-1] := NULL
    END METHOD

    INTERNAL METHOD Connection(number AS INT) AS BasicSerialConnection?
        RETURN _connections[number-1]
    END METHOD

    INTERNAL METHOD IsConfigured(number AS INT) AS LOGIC
        RETURN _options:SerialBufferSize > 0 .AND. _options:SerialEndpoints:ContainsKey(number)
    END METHOD

    INTERNAL METHOD Width(number AS INT) AS INT
        RETURN _widths[number-1]
    END METHOD

    INTERNAL METHOD SetWidth(number AS INT, columns AS INT) AS VOID
        IF columns < 1 .OR. columns > 255
            THROW BasicRuntimeException{5}
        ENDIF
        _widths[number-1] := columns
    END METHOD
END CLASS

INTERNAL SEALED CLASS BasicSerialConnection IMPLEMENTS IBasicCharacterDevice
    PRIVATE INITONLY _ports AS BasicSerialPorts
    PRIVATE INITONLY _endpoint AS IBasicSerialEndpoint
    PRIVATE INITONLY _capacity AS INT
    PRIVATE INITONLY _dataMask AS INT
    PRIVATE INITONLY _errors AS BasicDosErrors
    PRIVATE _lastWasCr AS LOGIC
    PRIVATE _disposed AS LOGIC
    INTERNAL PROPERTY Number AS INT AUTO GET
    INTERNAL PROPERTY Settings AS BasicSerialSettings AUTO GET
    INTERNAL PROPERTY Column AS INT AUTO GET PRIVATE SET
    INTERNAL PROPERTY Width AS INT => _ports:Width(Number)
    INTERNAL PROPERTY AvailableBytes AS INT
        GET
            TRY
                RETURN _endpoint:AvailableBytes
            CATCH ex AS BasicRuntimeException
                THROW _errors:SerialFailure(Number,ex)
            END TRY
        END GET
    END PROPERTY
    INTERNAL PROPERTY FreeBytes AS INT => Math.Max(0,_capacity-AvailableBytes)
    INTERNAL PROPERTY ModemStatus AS BYTE
        GET
            TRY
                RETURN _endpoint:ModemStatus
            CATCH ex AS BasicRuntimeException
                THROW _errors:SerialFailure(Number,ex)
            END TRY
        END GET
    END PROPERTY

    INTERNAL CONSTRUCTOR(ports AS BasicSerialPorts, number AS INT, settings AS BasicSerialSettings, endpoint AS IBasicSerialEndpoint, capacity AS INT, errors AS BasicDosErrors)
        _ports := ports
        SELF:Number := number
        SELF:Settings := settings
        _endpoint := endpoint
        _capacity := capacity
        _dataMask := (1 << settings:DataBits)-1
        _errors := errors
    END CONSTRUCTOR

    PUBLIC METHOD ReadByte(cancellation AS CancellationToken) AS INT
        RETURN ReadEndpointByte(cancellation,FALSE)
    END METHOD

    INTERNAL METHOD ReadPortByte(cancellation AS CancellationToken) AS INT
        RETURN ReadEndpointByte(cancellation,TRUE)
    END METHOD

    INTERNAL METHOD CheckReceiveFaults() AS VOID
        TRY
            VAR control := _endpoint ASTYPE IBasicSerialReceiveControl
            control?:CheckReceiveFaults()
        CATCH ex AS BasicRuntimeException
            THROW _errors:SerialFailure(Number,ex)
        END TRY
    END METHOD

    PRIVATE METHOD ReadEndpointByte(cancellation AS CancellationToken, rawPort AS LOGIC) AS INT
        TRY
            VAR control := _endpoint ASTYPE IBasicSerialReceiveControl
            VAR character := IIF(rawPort .AND. control != NULL,control:ReadPortByte(cancellation),_endpoint:ReadByte(cancellation))
            RETURN IIF(character < 0,-1,character & _dataMask)
        CATCH ex AS BasicRuntimeException
            THROW _errors:SerialFailure(Number,ex)
        END TRY
    END METHOD

    PUBLIC METHOD WriteByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        TRY
            _endpoint:WriteByte((BYTE)(character & _dataMask),cancellation)
        CATCH ex AS BasicRuntimeException
            THROW _errors:SerialFailure(Number,ex)
        END TRY
    END METHOD

    INTERNAL METHOD WriteFormattedByte(character AS BYTE, cancellation AS CancellationToken) AS VOID
        IF character != 10 .OR. !_lastWasCr
            WriteByte(character,cancellation)
        ENDIF
        _lastWasCr := character == 13
        IF character == 13
            Column := 0
            IF Settings:AppendLineFeed
                WriteByte(10,cancellation)
            ENDIF
        ELSEIF character == 8
            Column := Math.Max(0,Column-1)
        ELSEIF character >= 32
            Column := (Column+1) & 255
        ENDIF
    END METHOD

    PUBLIC METHOD Dispose() AS VOID
        IF _disposed
            RETURN
        ENDIF
        _disposed := TRUE
        TRY
            _endpoint:Dispose()
        FINALLY
            _ports:Release(Number)
        END TRY
    END METHOD
END CLASS
