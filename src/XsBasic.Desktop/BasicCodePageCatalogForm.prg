USING System.Drawing
USING System.Windows.Forms
USING XsBasic.Core
NAMESPACE XsBasic.Desktop

PUBLIC SEALED CLASS BasicCodePageCatalogForm INHERIT Form
    PRIVATE INITONLY _listing AS TextBox
    PUBLIC PROPERTY CatalogText AS STRING => _listing:Text

    PUBLIC CONSTRUCTOR()
        SUPER()
        SELF:Text := "XsBasic - Supported code pages"
        SELF:StartPosition := FormStartPosition.CenterScreen
        SELF:ClientSize := Size{900,540}
        SELF:MinimumSize := Size{420,300}
        _listing := TextBox{}
        _listing:Multiline := TRUE
        _listing:ReadOnly := TRUE
        _listing:WordWrap := FALSE
        _listing:ScrollBars := ScrollBars.Both
        _listing:Font := Font{FontFamily.GenericMonospace,(REAL4)10}
        _listing:Text := BasicCodePage.CatalogText()
        _listing:SelectionStart := 0
        _listing:SelectionLength := 0
        _listing:Dock := DockStyle.Fill
        VAR buttons := FlowLayoutPanel{}
        buttons:Dock := DockStyle.Bottom
        buttons:Height := 44
        buttons:Padding := Padding{6}
        buttons:FlowDirection := FlowDirection.RightToLeft
        VAR closeButton := Button{}
        closeButton:Text := "Close"
        closeButton:DialogResult := DialogResult.OK
        closeButton:AutoSize := TRUE
        buttons:Controls:Add(closeButton)
        SELF:AcceptButton := closeButton
        SELF:CancelButton := closeButton
        SELF:Controls:Add(_listing)
        SELF:Controls:Add(buttons)
    END CONSTRUCTOR
END CLASS
