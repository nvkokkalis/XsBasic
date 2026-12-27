USING System
USING System.Diagnostics
USING System.Runtime.InteropServices
NAMESPACE XsBasic.Core

[StructLayout(LayoutKind.Sequential)];
INTERNAL STRUCT BasicJoystickPosition
    PUBLIC X AS DWORD
    PUBLIC Y AS DWORD
    PUBLIC Z AS DWORD
    PUBLIC Buttons AS DWORD
END STRUCT

[StructLayout(LayoutKind.Sequential,CharSet := CharSet.Unicode)];
INTERNAL STRUCT BasicJoystickCapabilities
    PUBLIC Manufacturer AS WORD
    PUBLIC Product AS WORD
    [MarshalAs(UnmanagedType.ByValTStr,SizeConst := 32)];
    PUBLIC Name AS STRING
    PUBLIC XMinimum AS DWORD
    PUBLIC XMaximum AS DWORD
    PUBLIC YMinimum AS DWORD
    PUBLIC YMaximum AS DWORD
    PUBLIC ZMinimum AS DWORD
    PUBLIC ZMaximum AS DWORD
    PUBLIC ButtonCount AS DWORD
    PUBLIC PeriodMinimum AS DWORD
    PUBLIC PeriodMaximum AS DWORD
    PUBLIC RMinimum AS DWORD
    PUBLIC RMaximum AS DWORD
    PUBLIC UMinimum AS DWORD
    PUBLIC UMaximum AS DWORD
    PUBLIC VMinimum AS DWORD
    PUBLIC VMaximum AS DWORD
    PUBLIC Capabilities AS DWORD
    PUBLIC MaximumAxes AS DWORD
    PUBLIC AxisCount AS DWORD
    PUBLIC MaximumButtons AS DWORD
    [MarshalAs(UnmanagedType.ByValTStr,SizeConst := 32)];
    PUBLIC RegistryKey AS STRING
    [MarshalAs(UnmanagedType.ByValTStr,SizeConst := 260)];
    PUBLIC DriverName AS STRING
END STRUCT

// Optional Windows controller polling samples the first two joystick units.
// An absent or disconnected device is returned to its neutral position.
INTERNAL SEALED CLASS BasicWindowsJoystickSource IMPLEMENTS IBasicJoystickSource
    PRIVATE _lastPoll := -1 AS INT64

    [DllImport("winmm.dll",EntryPoint := "joyGetPos")];
    PRIVATE STATIC EXTERN METHOD GetPosition(number AS DWORD, position OUT BasicJoystickPosition) AS DWORD
    [DllImport("winmm.dll",EntryPoint := "joyGetDevCapsW",CharSet := CharSet.Unicode)];
    PRIVATE STATIC EXTERN METHOD GetCapabilities(number AS UIntPtr, capabilities OUT BasicJoystickCapabilities, size AS DWORD) AS DWORD

    PUBLIC METHOD Poll(deviceInput AS BasicPeripheralInput) AS VOID
        IF !OperatingSystem.IsWindows()
            RETURN
        ENDIF
        VAR now := Stopwatch.GetTimestamp()
        IF _lastPoll >= 0 .AND. Stopwatch.GetElapsedTime(_lastPoll,now).TotalMilliseconds < 10
            RETURN
        ENDIF
        _lastPoll := now
        FOR VAR number := 0 UPTO 1
            IF GetPosition((DWORD)number,OUT VAR position) != 0
                deviceInput:PostJoystick(number,128,128,FALSE,FALSE)
                LOOP
            ENDIF
            VAR x := Normalize(position:X,0,65535)
            VAR y := Normalize(position:Y,0,65535)
            IF GetCapabilities(UIntPtr{(DWORD)number},OUT VAR capabilities,(DWORD)Marshal.SizeOf<BasicJoystickCapabilities>()) == 0
                x := Normalize(position:X,capabilities:XMinimum,capabilities:XMaximum)
                y := Normalize(position:Y,capabilities:YMinimum,capabilities:YMaximum)
            ENDIF
            deviceInput:PostJoystick(number,x,y,(position:Buttons & 1) != 0,(position:Buttons & 2) != 0)
        NEXT
    END METHOD

    PRIVATE STATIC METHOD Normalize(value AS DWORD, minimum AS DWORD, maximum AS DWORD) AS INT
        IF maximum <= minimum
            RETURN 128
        ENDIF
        RETURN 1+(INT)Math.Round(Math.Clamp(((REAL8)value-minimum)/(maximum-minimum),0.0,1.0)*253.0)
    END METHOD
END CLASS
