USING System
USING System.Windows.Forms
NAMESPACE XsBasic.Desktop

[STAThread];
FUNCTION Start(args AS STRING[]) AS INT
    Application.SetHighDpiMode(HighDpiMode.PerMonitorV2)
    Application.EnableVisualStyles()
    Application.SetCompatibleTextRenderingDefault(FALSE)
    VAR filename := IIF(args:Length > 0,args[0],NULL)
    VAR window := BasicDesktopForm{filename}
    TRY
        Application.Run(window)
    FINALLY
        window:Dispose()
    END TRY
    RETURN window:ExitCode
END FUNCTION
