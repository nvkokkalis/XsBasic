USING System
USING System.Diagnostics
USING System.Drawing
USING System.IO
USING System.Linq
USING System.Runtime.ExceptionServices
USING System.Threading
USING System.Windows.Forms
USING Xunit
USING XsBasic.Core
USING XsBasic.Desktop
NAMESPACE XsBasic.Desktop.Tests

PUBLIC CLASS SourceEditorPresentationTests
    [Fact];
    PUBLIC METHOD NativeControlStylesLocalizedSourceAndSupportsSearchNavigationAndUndo() AS VOID
        RunOnSta({ =>
            VAR page := BasicCodePage.Get(737)
            VAR program := BasicProgram{page}
            VAR value := page:Decode(<BYTE>{130,225,170})
            program:TryEdit(e"10 PRINT \""+value+e"\"")
            program:TryEdit(e"20 PRINT \"SAMPLE\":REM SAMPLE")
            program:TryEdit("30 END")
            VAR document := BasicSourceDocument{program}
            USING VAR window := Form{}
            USING VAR source := BasicSourceTextControl{document}
            window:ClientSize := Size{800,400}
            window:ShowInTaskbar := FALSE
            source:Dock := DockStyle.Fill
            window:Controls:Add(source)
            window:Show()
            Application.DoEvents()
            Assert.Equal(document:Text,source:Text)
            Assert.Equal(BasicSourceTextControl.StyleFor(BasicTokenKind.Keyword),source:GetStyleAt(3))
            VAR literalPosition := source:Text:IndexOf(value,StringComparison.Ordinal)
            Assert.Equal(BasicSourceTextControl.StyleFor(BasicTokenKind.StringLiteral),source:GetStyleAt(literalPosition))
            Assert.False(source:Modified)
            Assert.True(source:GoToBasicLine(20))
            Assert.Equal(20,source:CurrentBasicLine)
            Assert.True(source:FindSource("sample",FALSE))
            Assert.Equal("SAMPLE",source:SelectedText)
            Assert.Equal(2,source:ReplaceAllSource("SAMPLE","EXAMPLE",TRUE))
            Assert.Contains(e"20 PRINT \"EXAMPLE\":REM EXAMPLE",source:Text)
            Assert.True(source:CanUndo)
            source:Undo()
            Assert.Equal(document:Text,source:Text)
            source:Redo()
            Assert.Contains("REM EXAMPLE",source:Text)
            source:Undo()
            source:GotoPosition(source:TextLength)
            source:ReplaceSelection(e"40 REM "+value+e"\r\n")
            source:Refresh()
            Application.DoEvents()
            VAR commentPosition := source:Text:LastIndexOf(value,StringComparison.Ordinal)
            Assert.Equal(BasicSourceTextControl.StyleFor(BasicTokenKind.Comment),source:GetStyleAt(commentPosition))
            source:SelectDiagnostic(BasicSourceException{"Invalid row",2,1,20})
            Assert.Equal(e"20 PRINT \"SAMPLE\":REM SAMPLE",source:SelectedText)
            IF Environment.GetEnvironmentVariable("XSBASIC_VERIFY_CLIPBOARD") == "1"
                VerifyClipboard(source,value)
            ENDIF
            window:Close()
        })
    END METHOD

    [Fact];
    PUBLIC METHOD DesktopEditButtonOpensTheModalEditorAndRunExecutesTheUpdatedGreekProgram() AS VOID
        RunOnSta({ =>
            VAR page := BasicCodePage.Get(737)
            VAR printers := BasicPrinters{NULL,page}
            VAR value := page:Decode(<BYTE>{130,225,170})
            VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
            VAR savedFile := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
            TRY
                File.WriteAllBytes(filename,page:Encode(e"10 PRINT \"ORIGINAL\"\r\n20 END\r\n"))
                USING VAR terminal := BasicDesktopForm{filename,printers,BasicVideoProfile.Ega,FALSE,BasicSessionOptions{codePage := page}}
                VAR toolbar := Assert.Single(terminal:Controls:OfType<ToolStrip>())
                VAR sourceButton := (ToolStripButton)toolbar:Items["EditSourceButton"]
                USING VAR timer := System.Windows.Forms.Timer{}
                timer:Interval := 30
                VAR deadline := Stopwatch.StartNew()
                LOCAL stage := 0 AS INT
                LOCAL failure := NULL AS ExceptionDispatchInfo?
                timer:Tick += { sender,e =>
                    TRY
                        IF deadline:Elapsed > TimeSpan.FromSeconds(12)
                            THROW TimeoutException{"Desktop source editor did not complete stage "+stage:ToString()+"."}
                        ENDIF
                        VAR editor := Application.OpenForms:OfType<BasicSourceEditorForm>():FirstOrDefault()
                        SWITCH stage
                        CASE 0
                            IF sourceButton:Enabled
                                stage := 1
                                sourceButton:PerformClick()
                            ENDIF
                        CASE 1
                            IF editor != NULL
                                Assert.Equal(e"10 PRINT \"ORIGINAL\"\r\n20 END\r\n",editor:SourceControl:Text)
                                Assert.False(sourceButton:Enabled)
                                VAR editMenu := (ToolStripMenuItem)editor:MainMenuStrip:Items[1]
                                Assert.Equal(Keys.Control | Keys.C,((ToolStripMenuItem)editMenu:DropDownItems[4]):ShortcutKeys)
                                Assert.Equal(Keys.Control | Keys.V,((ToolStripMenuItem)editMenu:DropDownItems[5]):ShortcutKeys)
                                stage := 2
                                editor:Close()
                            ENDIF
                        CASE 2
                            IF sourceButton:Enabled
                                stage := 3
                                sourceButton:PerformClick()
                            ENDIF
                        CASE 3
                            IF editor != NULL
                                Assert.Contains("ORIGINAL",editor:SourceControl:Text)
                                editor:SourceControl:Text := e"10 LPRINT \""+value+e"\"\r\n20 SYSTEM\r\n"
                                VAR draft := editor:SourceControl:SourceDocument:Parse(editor:SourceControl:Text)
                                Assert.True(editor:SaveDraftTo(draft,savedFile,BasicProgramFormat.Tokenized))
                                Assert.False(editor:SourceControl:Modified)
                                Assert.Equal((BYTE)255,File.ReadAllBytes(savedFile)[0])
                                Assert.True(editor:OpenSourceFile(savedFile))
                                Assert.Contains(value,editor:SourceControl:Text)
                                VAR programMenu := (ToolStripMenuItem)editor:MainMenuStrip:Items[2]
                                VAR runItem := (ToolStripMenuItem)programMenu:DropDownItems[1]
                                Assert.Equal(Keys.F5,runItem:ShortcutKeys)
                                stage := 4
                                runItem:PerformClick()
                            ENDIF
                        END SWITCH
                    CATCH ex AS Exception
                        failure := ExceptionDispatchInfo.Capture(ex)
                        timer:Stop()
                        Application.OpenForms:OfType<BasicSourceEditorForm>():FirstOrDefault()?:Abort()
                        terminal:Close()
                    END TRY
                }
                timer:Start()
                Application.Run(terminal)
                timer:Stop()
                failure?:Throw()
                Assert.Equal(4,stage)
                Assert.Equal(0,terminal:ExitCode)
                Assert.Equal(<BYTE>{130,225,170,13,10},printers:GetPort(1):GetBytes())
            FINALLY
                File.Delete(filename)
                File.Delete(savedFile)
            END TRY
        })
    END METHOD

    PRIVATE STATIC METHOD VerifyClipboard(source AS BasicSourceTextControl, value AS STRING) AS VOID
        // The ordinary suite also runs in a sandbox without an interactive
        // clipboard. The explicit local probe restores the preceding data.
        VAR previousClipboard := Clipboard.GetDataObject()
        VAR marker := "XSBASIC-"+Guid.NewGuid():ToString("N")+"-"+value
        TRY
            source:GotoPosition(source:TextLength)
            source:ReplaceSelection(marker)
            source:SetSelection(source:TextLength,source:TextLength-marker:Length)
            source:Copy()
            Assert.Equal(marker,Clipboard.GetText())
            source:GotoPosition(source:TextLength)
            source:Paste()
            Assert.EndsWith(marker+marker,source:Text)
        FINALLY
            IF Clipboard.GetText() == marker
                IF previousClipboard == NULL
                    Clipboard.Clear()
                ELSE
                    Clipboard.SetDataObject(previousClipboard,TRUE)
                ENDIF
            ENDIF
        END TRY
    END METHOD

    PRIVATE STATIC METHOD RunOnSta(action AS Action) AS VOID
        LOCAL failure := NULL AS ExceptionDispatchInfo?
        VAR worker := Thread{{ =>
            TRY
                action()
            CATCH ex AS Exception
                failure := ExceptionDispatchInfo.Capture(ex)
            END TRY
        }}
        worker:IsBackground := TRUE
        worker:SetApartmentState(ApartmentState.STA)
        worker:Start()
        Assert.True(worker:Join(TimeSpan.FromSeconds(25)))
        failure?:Throw()
    END METHOD
END CLASS
