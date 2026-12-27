USING System
USING System.IO
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

[STAThread];
FUNCTION Start(args AS STRING[]) AS INT
    Application.SetHighDpiMode(HighDpiMode.PerMonitorV2)
    Application.EnableVisualStyles()
    Application.SetCompatibleTextRenderingDefault(FALSE)
    TRY
        VAR options := BasicHostOptions{args,TRUE}
        USING VAR printerStream := options:OpenPrinterStream()
        VAR window := BasicDesktopForm{options:ProgramPath,BasicPrinters{printerStream},options:VideoProfile,options:DoubleMath,options:SessionOptions}
        TRY
            Application.Run(window)
        FINALLY
            window:Dispose()
        END TRY
        RETURN window:ExitCode
    CATCH ex AS ArgumentException
        MessageBox.Show(ex:Message,"XsBasic",MessageBoxButtons.OK,MessageBoxIcon.Error)
    CATCH ex AS IOException
        MessageBox.Show(ex:Message,"XsBasic",MessageBoxButtons.OK,MessageBoxIcon.Error)
    CATCH ex AS UnauthorizedAccessException
        MessageBox.Show(ex:Message,"XsBasic",MessageBoxButtons.OK,MessageBoxIcon.Error)
    END TRY
    RETURN 1
END FUNCTION
