USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

INTERNAL SEALED CLASS CapturingShell IMPLEMENTS IBasicShellService
    PUBLIC PROPERTY LastCommand AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY LastDirectory AS STRING AUTO GET PRIVATE SET := ""
    PUBLIC PROPERTY CapturedValue AS STRING AUTO GET PRIVATE SET := ""

    PUBLIC METHOD Run(command AS STRING?, workingDirectory AS STRING, environmentEntries AS IReadOnlyDictionary<STRING,STRING>, terminal AS BasicTextTerminal, cancellation AS CancellationToken) AS INT
        cancellation.ThrowIfCancellationRequested()
        LastCommand := command
        LastDirectory := workingDirectory
        CapturedValue := IIF(environmentEntries:TryGetValue("XS_SHELL_TEST",OUT VAR valueText),valueText,"")
        terminal:WriteText("CHILD")
        terminal:NewLine()
        RETURN 0
    END METHOD
END CLASS

PUBLIC CLASS ShellTests
    [Fact];
    PUBLIC METHOD DisabledAndInjectedShellUseTheSessionEnvironmentAndDirectory() AS VOID
        USING VAR disabled := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.False(disabled:SubmitLine("SHELL",cancel))
        Assert.True(disabled:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
        VAR folder := Directory.CreateTempSubdirectory("xsbasic-shell-"):FullName
        VAR dataPath := Path.Combine(folder,"DATA.DAT")
        TRY
            USING VAR output := StringWriter{}
            VAR mounts := Dictionary<CHAR,STRING>{}
            mounts:Add('A',folder)
            VAR shellService := CapturingShell{}
            VAR options := BasicSessionOptions{3,128,mounts,'A',shellService}
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            Assert.True(session:SubmitLine(e"ENVIRON \"XS_SHELL_TEST=CHILD VALUE\"",cancel))
            Assert.True(session:SubmitLine(e"OPEN \"DATA.DAT\" AS 1 LEN=12",cancel))
            Assert.True(session:SubmitLine(e"SHELL \"ECHO \"+CHR$(34)+\"quoted\"+CHR$(34)",cancel))
            Assert.Equal(e"ECHO \"quoted\"",shellService:LastCommand)
            Assert.Equal(folder,shellService:LastDirectory)
            Assert.Equal("CHILD VALUE",shellService:CapturedValue)
            Assert.Contains("CHILD",output:ToString())
            Assert.True(session:SubmitLine("IF PEEK(VARPTR(#1))<>4 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("SHELL",cancel))
            Assert.Null(shellService:LastCommand)
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(dataPath)
            Directory.Delete(folder)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ConfiguredWindowsCommandReceivesEnvironmentAndLeavesRedirectedBasicInput() AS VOID
        IF !OperatingSystem.IsWindows()
            RETURN
        ENDIF
        VAR executable := Environment.GetEnvironmentVariable("ComSpec") ?? "cmd.exe"
        VAR options := BasicHostOptions{<STRING>{"--shell",executable}}:SessionOptions
        Assert.NotNull(options:ShellService)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--shell",executable,"--shell",executable}} })
        USING VAR output := StringWriter{}
        USING VAR input := StringReader{"Z"}
        USING VAR session := BasicSession{BasicTextTerminal{input,output},BasicPrinters{},FALSE,options}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"ENVIRON \"XS_SHELL_TEST=ENV CHILD\"",cancel))
        Assert.True(session:SubmitLine(e"SHELL \"ECHO %XS_SHELL_TEST%\"",cancel))
        Assert.Contains("ENV CHILD",output:ToString())
        Assert.True(session:SubmitLine(e"SHELL \"ECHO \"+CHR$(34)+\"two words\"+CHR$(34)",cancel))
        Assert.Contains(e"\"two words\"",output:ToString())
        Assert.True(session:SubmitLine(e"IF INPUT$(1)<>\"Z\" THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"SHELL \"XS_BASIC_NONEXISTENT_COMMAND_7284\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>53 OR EXTERR(0)<>2 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD InteractiveWindowsShellConsumesInputThroughExitAndReturnsControl() AS VOID
        IF !OperatingSystem.IsWindows()
            RETURN
        ENDIF
        VAR options := BasicHostOptions{<STRING>{"--shell",Environment.GetEnvironmentVariable("ComSpec") ?? "cmd.exe"}}:SessionOptions
        USING VAR output := StringWriter{}
        USING VAR input := StringReader{e"echo INTERACTIVE\r\nexit\r\nZ"}
        USING VAR session := BasicSession{BasicTextTerminal{input,output},BasicPrinters{},FALSE,options}
        USING VAR deadline := CancellationTokenSource{TimeSpan.FromSeconds(10)}
        Assert.True(session:SubmitLine("SHELL",deadline:Token))
        Assert.Contains("INTERACTIVE",output:ToString())
        Assert.True(session:SubmitLine(e"IF INPUT$(1)<>\"Z\" THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD CancellationStopsOwnedShellAndReturnsTheNativeKeyboardToBasic() AS VOID
        IF !OperatingSystem.IsWindows()
            RETURN
        ENDIF
        VAR options := BasicHostOptions{<STRING>{"--shell",Environment.GetEnvironmentVariable("ComSpec") ?? "cmd.exe"}}:SessionOptions
        USING VAR keyboard := BasicKeyboardQueue{}
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{keyboard,output,BasicDisplayPublisher{}}
        USING VAR session := BasicSession{terminal,BasicPrinters{},FALSE,options}
        USING VAR cancellation := CancellationTokenSource{TimeSpan.FromMilliseconds(250)}
        Assert.False(session:SubmitLine("SHELL",cancellation:Token))
        Assert.Contains("Break",output:ToString())
        keyboard:PostCharacter(65)
        Assert.True(session:SubmitLine(e"IF INPUT$(1)<>\"A\" THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT \"AFTER\"",CancellationToken.None))
        Assert.Contains("AFTER",output:ToString())
    END METHOD
END CLASS
