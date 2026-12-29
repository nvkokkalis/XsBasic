USING System
USING System.Globalization
USING System.Text
USING Xunit
USING XsBasic.Desktop
NAMESPACE XsBasic.Desktop.Tests

PUBLIC CLASS SourceBufferTests
    [Fact];
    PUBLIC METHOD NormalizesLineBreaksAndNavigatesUnicodeTextElements() AS VOID
        VAR buffer := BasicSourceBuffer{}
        VAR emoji := Char.ConvertFromUtf32(0x1F600)
        VAR combining := e"e\u0301"
        buffer:Reset(e"10\tPRINT \"\u0391\"\n20 END\r30 REM "+emoji+combining)
        Assert.Equal(e"10\tPRINT \"\u0391\"\r\n20 END\r\n30 REM "+emoji+combining,buffer:Text)
        Assert.Equal(3,buffer:LineCount)
        Assert.Equal("20 END",buffer:LineText(1))
        Assert.Equal(8,buffer:GetColumn(3))
        VAR firstEnd := buffer:LineEnd(0)
        Assert.Equal(firstEnd+2,buffer:NextPosition(firstEnd))
        Assert.Equal(firstEnd,buffer:NormalizePosition(firstEnd+1))
        Assert.Equal(firstEnd,buffer:PreviousPosition(firstEnd+2))
        VAR emojiStart := buffer:Text:IndexOf(emoji,StringComparison.Ordinal)
        Assert.Equal(emojiStart+2,buffer:NextPosition(emojiStart))
        Assert.Equal(emojiStart,buffer:NormalizePosition(emojiStart+1))
        Assert.Equal(emojiStart,buffer:PreviousPosition(emojiStart+2))
        VAR clusterStart := emojiStart+2
        Assert.Equal(clusterStart+2,buffer:NextPosition(clusterStart))
        Assert.Equal(clusterStart,buffer:PreviousPosition(clusterStart+2))
        buffer:SetSelection(buffer:TextLength,buffer:TextLength)
        buffer:DeleteBackward(FALSE)
        Assert.EndsWith(emoji,buffer:Text)
        buffer:Undo()
        Assert.EndsWith(emoji+combining,buffer:Text)
        Assert.False(buffer:Modified)
    END METHOD

    [Fact];
    PUBLIC METHOD GroupsTypingAndDeletionAndRestoresSavePoints() AS VOID
        VAR buffer := BasicSourceBuffer{}
        buffer:Reset("10 ")
        buffer:SetSelection(3,3)
        buffer:ReplaceSelection("A",BasicSourceEditKind.Typing)
        buffer:ReplaceSelection("B",BasicSourceEditKind.Typing)
        Assert.Equal("10 AB",buffer:Text)
        Assert.True(buffer:Modified)
        buffer:Undo()
        Assert.Equal("10 ",buffer:Text)
        Assert.Equal(3,buffer:Caret)
        Assert.False(buffer:Modified)
        buffer:Redo()
        Assert.Equal("10 AB",buffer:Text)
        buffer:SetSavePoint()
        buffer:ReplaceSelection("C",BasicSourceEditKind.Typing)
        buffer:ReplaceSelection("D",BasicSourceEditKind.Typing)
        buffer:DeleteBackward(FALSE)
        buffer:DeleteBackward(FALSE)
        Assert.Equal("10 AB",buffer:Text)
        Assert.True(buffer:Modified)
        buffer:Undo()
        Assert.Equal("10 ABCD",buffer:Text)
        buffer:Undo()
        Assert.Equal("10 AB",buffer:Text)
        Assert.False(buffer:Modified)
        buffer:Redo()
        Assert.Equal("10 ABCD",buffer:Text)
        buffer:SetSelection(3,3)
        buffer:DeleteForward(FALSE)
        buffer:DeleteForward(FALSE)
        Assert.Equal("10 CD",buffer:Text)
        Assert.False(buffer:CanRedo)
        buffer:Undo()
        Assert.Equal("10 ABCD",buffer:Text)
        Assert.Equal(3,buffer:Caret)
    END METHOD

    [Fact];
    PUBLIC METHOD PreservesSelectionAndSupportsWordAndLineEdits() AS VOID
        VAR buffer := BasicSourceBuffer{}
        buffer:Reset(e"ONE TWO\r\nTHREE")
        Assert.Equal(4,buffer:NextWordPosition(0))
        Assert.Equal(4,buffer:PreviousWordPosition(7))
        buffer:SelectWord(5)
        Assert.Equal("TWO",buffer:SelectedText)
        buffer:ReplaceSelection("X")
        Assert.Equal(e"ONE X\r\nTHREE",buffer:Text)
        buffer:Undo()
        Assert.Equal("TWO",buffer:SelectedText)
        Assert.Equal(7,buffer:Caret)
        Assert.Equal(4,buffer:Anchor)
        buffer:SetSelection(4,7)
        buffer:ReplaceSelection("X")
        buffer:Undo()
        Assert.Equal(4,buffer:Caret)
        Assert.Equal(7,buffer:Anchor)
        buffer:SetSelection(7,7)
        buffer:DeleteForward(FALSE)
        Assert.Equal("ONE TWOTHREE",buffer:Text)
        Assert.Equal(1,buffer:LineCount)
        buffer:Undo()
        Assert.Equal(2,buffer:LineCount)
        buffer:ReadOnly := TRUE
        buffer:SetSelection(3,0)
        buffer:ReplaceSelection("X")
        buffer:DeleteBackward(FALSE)
        buffer:Undo()
        Assert.Equal(e"ONE TWO\r\nTHREE",buffer:Text)
        Assert.Equal("ONE",buffer:SelectedText)
        Assert.False(buffer:CanUndo)
    END METHOD

    [Fact];
    PUBLIC METHOD SearchWrapsAndReplaceAllIsOneLiteralEdit() AS VOID
        VAR buffer := BasicSourceBuffer{}
        buffer:Reset(e"AA aa\r\nAa \u0391\u03B1")
        buffer:SetSelection(buffer:TextLength,buffer:TextLength)
        Assert.True(buffer:FindSource("aa",FALSE))
        Assert.Equal("AA",buffer:SelectedText)
        Assert.Equal(3,buffer:ReplaceAllSource("aa","aaaa",FALSE))
        Assert.Equal(e"aaaa aaaa\r\naaaa \u0391\u03B1",buffer:Text)
        buffer:Undo()
        Assert.Equal(e"AA aa\r\nAa \u0391\u03B1",buffer:Text)
        Assert.Equal("AA",buffer:SelectedText)
        Assert.False(buffer:Modified)
        buffer:Redo()
        Assert.Equal(e"aaaa aaaa\r\naaaa \u0391\u03B1",buffer:Text)
        Assert.Equal(2,buffer:ReplaceAllSource(e"\u03B1","X",FALSE))
        Assert.EndsWith("XX",buffer:Text)
        Assert.Equal(0,buffer:ReplaceAllSource("","X",FALSE))
        buffer:Reset("AA aa")
        Assert.True(buffer:FindSource("aa",TRUE))
        Assert.Equal(3,buffer:SelectionStart)
        Assert.True(buffer:ReplaceSource("aa","Z",TRUE))
        Assert.Equal("AA Z",buffer:Text)
    END METHOD

    [Fact];
    PUBLIC METHOD IndentationAndLargeDraftEditsRemainReversible() AS VOID
        VAR buffer := BasicSourceBuffer{}
        VAR original := e"10 A\r\n20 B\r\n30 C"
        buffer:Reset(original)
        buffer:SetSelection(buffer:LineStart(2),0)
        buffer:IndentSelection(FALSE)
        Assert.Equal(e"\t10 A\r\n\t20 B\r\n30 C",buffer:Text)
        buffer:Undo()
        Assert.Equal(original,buffer:Text)
        buffer:Redo()
        buffer:IndentSelection(TRUE)
        Assert.Equal(original,buffer:Text)
        VAR large := StringBuilder{}
        FOR VAR index := 1 UPTO 10000
            large:Append(index:ToString(CultureInfo.InvariantCulture)):Append(e" REM SAMPLE\r\n")
        NEXT
        VAR source := large:ToString()
        buffer:Reset(source)
        Assert.Equal(10001,buffer:LineCount)
        VAR position := buffer:LineStart(5000)
        buffer:SetSelection(position,position)
        buffer:ReplaceSelection(e"5000 REM INSERTED\r\n")
        Assert.Equal(10002,buffer:LineCount)
        Assert.Equal("5000 REM INSERTED",buffer:LineText(5000))
        Assert.Equal("5001 REM SAMPLE",buffer:LineText(5001))
        buffer:Undo()
        Assert.Equal(source,buffer:Text)
        Assert.Equal(10001,buffer:LineCount)
        Assert.False(buffer:Modified)
    END METHOD
END CLASS
