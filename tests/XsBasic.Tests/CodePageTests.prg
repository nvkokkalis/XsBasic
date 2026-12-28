USING System
USING System.IO
USING System.Text
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS CodePageTests
    [Fact];
    PUBLIC METHOD EveryListedCodePagePreservesAllByteValues() AS VOID
        VAR bytes := BYTE[]{256}
        FOR VAR index := 0 UPTO 255
            bytes[index] := (BYTE)index
        NEXT
        Assert.True(BasicCodePage.Available:Length >= 57)
        LOCAL previous := 0 AS INT
        FOREACH page AS BasicCodePage IN BasicCodePage.Available
            Assert.True(page:Number > previous)
            previous := page:Number
            Assert.Same(page,BasicCodePage.Get(page:Number))
            Assert.Same(page,BasicCodePage.Parse(page:Name))
            FOREACH aliasName AS STRING IN page:Aliases
                Assert.Same(page,BasicCodePage.Parse(aliasName))
            NEXT
            VAR text := page:Decode(bytes)
            Assert.Equal(256,text:Length)
            FOR VAR index := 0 UPTO 127
                Assert.Equal((CHAR)index,text[index])
            NEXT
            Assert.Equal(bytes,page:Encode(text))
            USING VAR stream := MemoryStream{}
            BEGIN USING VAR writer := StreamWriter{stream,page:DosEncoding,128,TRUE}
                writer:Write(text)
            END USING
            Assert.Equal(bytes,stream:ToArray())
            stream:Position := 0
            USING VAR reader := StreamReader{stream,page:DosEncoding,FALSE,128,TRUE}
            Assert.Equal(text,reader:ReadToEnd())
        NEXT
        Assert.Same(BasicCodePage.Default,BasicSessionOptions{}:CodePage)
        Assert.Equal(437,BasicCodePage.Default:Number)
    END METHOD

    [Fact];
    PUBLIC METHOD GreekMappingsUseTheirPublishedByteValues() AS VOID
        VAR greek := e"\u0391\u03B1\u03AC\u03C2"
        Assert.Equal(<BYTE>{0x80,0x98,0xE1,0xAA},BasicCodePage.Get(737):Encode(greek))
        Assert.Equal(<BYTE>{0xA4,0xD6,0x9B,0xED},BasicCodePage.Get(851):Encode(greek))
        Assert.Equal(<BYTE>{0xA4,0xD6,0x9B,0xED},BasicCodePage.Get(869):Encode(greek))
        Assert.Equal(<BYTE>{0xC1,0xE1,0xDC,0xF2},BasicCodePage.Get(1253):Encode(greek))
        Assert.Equal(<BYTE>{0xC1,0xE1,0xDC,0xF2},BasicCodePage.Get(28597):Encode(greek))
        Assert.Equal(e"\u00C7",BasicCodePage.Get(851):Decode(<BYTE>{0x80}))
        Assert.Equal(e"\u0109",BasicCodePage.Get(853):Decode(<BYTE>{0x86}))
        Assert.Equal(e"\u05D0",BasicCodePage.Get(856):Decode(<BYTE>{0x80}))
        Assert.Same(BasicCodePage.Get(737),BasicCodePage.Parse("437g"))
        Assert.Same(BasicCodePage.Get(28597),BasicCodePage.Parse("elot-928"))
        Assert.Throws<ArgumentException>({ => BasicCodePage.Parse("932") })
        Assert.Throws<ArgumentException>({ => BasicCodePage.Parse("65001") })
        Assert.Throws<ArgumentException>({ => BasicCodePage.Get(0) })
        Assert.Equal(5,Assert.Throws<BasicRuntimeException>({ => BasicCodePage.Get(737):Encode(e"\u4E00") }):Code)
    END METHOD

    [Fact];
    PUBLIC METHOD CustomMappingsPreserveAliasesAndUndefinedBytes() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".ucp")
        TRY
            File.WriteAllText(filename,e"# Greek example\n01:263A\n80:0391\n81:0391\n82:03B1\n",Encoding.UTF8)
            VAR page := BasicCodePage.LoadMap(filename)
            VAR bytes := <BYTE>{1,0x80,0x81,0x82,0x83}
            VAR text := page:Decode(bytes)
            Assert.Equal(5,text:Length)
            Assert.Equal(bytes,page:Encode(text))
            Assert.Equal(<BYTE>{0x80},page:Encode(e"\u0391"))
            Assert.Equal(e"\u0001\u0391\u0391\u03B1\uFFFD",page:DecodeDisplay(bytes))
            File.WriteAllText(filename,e"41:0391\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"80:0391\n80:0392\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"80:D800\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
            File.WriteAllText(filename,e"8080:0391\n",Encoding.UTF8)
            Assert.Throws<ArgumentException>({ => BasicCodePage.LoadMap(filename) })
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
END CLASS
