USING System
USING System.Threading
NAMESPACE XsBasic.Core

// IBM Async Communications Adapter (8250). Data and modem status use the
// same open connection as BASIC file I/O. Register programming is guest
// state; the configured host endpoint retains its OPEN line settings.
INTERNAL SEALED CLASS BasicUartRegisters
    PRIVATE INITONLY _ports AS BasicSerialPorts
    PRIVATE INITONLY _number AS INT
    PRIVATE _connection AS BasicSerialConnection?
    PRIVATE _divisor := 384 AS INT
    PRIVATE _interruptEnable AS BYTE
    PRIVATE _lineControl := 0x1A AS BYTE
    PRIVATE _modemControl AS BYTE
    PRIVATE _scratch AS BYTE
    PRIVATE _lastModemStatus AS INT
    INTERNAL PROPERTY BaseAddress AS INT AUTO GET
    INTERNAL PROPERTY Present AS LOGIC => _ports:IsConfigured(_number)
    PRIVATE PROPERTY DivisorAccess AS LOGIC => (_lineControl & 128) != 0
    PRIVATE PROPERTY DataReady AS LOGIC => _connection != NULL .AND. _connection:AvailableBytes > 0

    INTERNAL CONSTRUCTOR(ports AS BasicSerialPorts, number AS INT, address AS INT)
        _ports := ports
        _number := number
        SELF:BaseAddress := address
    END CONSTRUCTOR

    INTERNAL METHOD Contains(port AS INT) AS LOGIC
        RETURN port >= BaseAddress .AND. port < BaseAddress+8
    END METHOD

    PRIVATE METHOD SynchronizeConnection() AS VOID
        VAR connection := _ports:Connection(_number)
        IF Object.ReferenceEquals(_connection,connection)
            RETURN
        ENDIF
        _connection := connection
        IF connection == NULL
            RETURN
        ENDIF
        VAR settings := connection:Settings
        _divisor := Math.Clamp(115200/settings:BaudRate,1,65535)
        VAR flags := settings:DataBits-5 | IIF(settings:StopBits > 1,4,0)
        SWITCH settings:Parity
        CASE 'O'
            flags |= 8
        CASE 'E'
            flags |= 24
        CASE 'M'
            flags |= 40
        CASE 'S'
            flags |= 56
        END SWITCH
        _lineControl := (BYTE)flags
        _interruptEnable := 1
        _modemControl := (BYTE)(9 | IIF(settings:SuppressRts,0,2))
        _lastModemStatus := connection:ModemStatus & 240
    END METHOD

    PRIVATE METHOD ReadModemStatus() AS INT
        VAR status := IIF(_connection == NULL,0,_connection:ModemStatus & 240)
        VAR changes := ((_lastModemStatus ~ status) >> 4) & 11
        IF (_lastModemStatus & 64) != 0 .AND. (status & 64) == 0
            changes |= 4
        ENDIF
        _lastModemStatus := status
        RETURN status | changes
    END METHOD

    INTERNAL METHOD Read(port AS INT, cancellation AS CancellationToken) AS INT
        IF !Present
            RETURN 0
        ENDIF
        SynchronizeConnection()
        SWITCH port-BaseAddress
        CASE 0
            IF DivisorAccess
                RETURN _divisor & 255
            ENDIF
            IF DataReady
                RETURN Math.Max(0,_connection:ReadPortByte(cancellation))
            ENDIF
            RETURN 0
        CASE 1
            RETURN IIF(DivisorAccess,(_divisor >> 8) & 255,_interruptEnable)
        CASE 2
            IF (_interruptEnable & 1) != 0 .AND. DataReady
                RETURN 4
            ENDIF
            RETURN IIF((_interruptEnable & 2) != 0,2,1)
        CASE 3
            RETURN _lineControl
        CASE 4
            RETURN _modemControl
        CASE 5
            RETURN 0x60 | IIF(DataReady,1,0)
        CASE 6
            RETURN ReadModemStatus()
        OTHERWISE
            RETURN _scratch
        END SWITCH
    END METHOD

    INTERNAL METHOD Write(port AS INT, value AS BYTE, cancellation AS CancellationToken) AS VOID
        IF !Present
            RETURN
        ENDIF
        SynchronizeConnection()
        SWITCH port-BaseAddress
        CASE 0
            IF DivisorAccess
                _divisor := (_divisor & 0xFF00) | value
            ELSE
                _connection?:WriteByte(value,cancellation)
            ENDIF
        CASE 1
            IF DivisorAccess
                _divisor := (_divisor & 255) | ((INT)value << 8)
            ELSE
                _interruptEnable := (BYTE)(value & 15)
            ENDIF
        CASE 3
            _lineControl := value
        CASE 4
            _modemControl := (BYTE)(value & 31)
        CASE 7
            _scratch := value
        END SWITCH
    END METHOD
END CLASS
