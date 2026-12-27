USING System
USING System.Collections.Generic
USING System.IO
USING System.Reflection
USING System.Text.Json
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS CompatibilityInventoryTests
    [Fact];
    PUBLIC METHOD ReferenceEntriesHaveUniqueFormsAndTraceableEvidence() AS VOID
        USING VAR inventory := JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory,"CompatibilityForms.json")))
        VAR entryIds := HashSet<STRING>{StringComparer.Ordinal}
        VAR availableTests := HashSet<STRING>{StringComparer.Ordinal}
        FOREACH testClass AS Type IN typeof(CompatibilityInventoryTests):Assembly:GetTypes()
            FOREACH testMethod AS MethodInfo IN testClass:GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static)
                IF testMethod:IsDefined(typeof(FactAttribute),TRUE)
                    availableTests:Add(testClass:FullName+"."+testMethod:Name)
                ENDIF
            NEXT
        NEXT
        VAR statements := 0
        VAR functions := 0
        VAR standardStatements := 0
        VAR standardFunctions := 0
        FOREACH entry AS JsonElement IN inventory:RootElement:GetProperty("entries"):EnumerateArray()
            VAR kind := entry:GetProperty("kind"):GetString()
            VAR id := entry:GetProperty("id"):GetString()
            VAR scope := entry:GetProperty("scope"):GetString()
            VAR entryId := kind+"/"+id
            Assert.True(entryIds:Add(entryId),entryId)
            Assert.False(String.IsNullOrWhiteSpace(entry:GetProperty("reference"):GetString()),entryId)
            IF kind == "statement"
                statements++
                standardStatements += IIF(scope == "standard",1,0)
            ELSEIF kind == "function"
                functions++
                standardFunctions += IIF(scope == "standard",1,0)
            ENDIF
            VAR forms := entry:GetProperty("forms")
            Assert.True(forms:GetArrayLength() > 0,entryId)
            VAR syntaxForms := HashSet<STRING>{StringComparer.Ordinal}
            FOREACH form AS JsonElement IN forms:EnumerateArray()
                VAR syntax := form:GetProperty("syntax"):GetString()
                VAR status := form:GetProperty("status"):GetString()
                Assert.False(String.IsNullOrWhiteSpace(syntax),entryId)
                Assert.True(syntaxForms:Add(syntax),entryId+" "+syntax)
                Assert.True(inventory:RootElement:GetProperty("statusLegend"):TryGetProperty(status,OUT VAR _),entryId+" "+status)
                VAR tests := form:GetProperty("tests")
                Assert.NotEqual("pending",status)
                IF scope == "standard"
                    Assert.NotEqual("deferred",status)
                ENDIF
                IF status != "deferred"
                    Assert.True(tests:GetArrayLength() > 0,entryId+" "+syntax)
                    Assert.True(form:GetProperty("evidence"):GetArrayLength() > 0,entryId+" "+syntax)
                ENDIF
                IF status == "awaiting-reference"
                    Assert.True(entry:TryGetProperty("note",OUT VAR reviewNote),entryId)
                    Assert.False(String.IsNullOrWhiteSpace(reviewNote:GetString()),entryId)
                ENDIF
                FOREACH test AS JsonElement IN tests:EnumerateArray()
                    VAR name := test:GetString()
                    IF name:StartsWith("XsBasic.Tests.",StringComparison.Ordinal)
                        Assert.True(availableTests:Contains(name),name)
                    ELSE
                        Assert.True(name:StartsWith("XsBasic.Desktop.Tests.",StringComparison.Ordinal),name)
                    ENDIF
                NEXT
            NEXT
        NEXT
        Assert.Equal(124,statements)
        Assert.Equal(67,functions)
        Assert.Equal(118,standardStatements)
        Assert.Equal(66,standardFunctions)
    END METHOD

    [Fact];
    PUBLIC METHOD EveryStandardKeywordTokenMatchesTheReferenceFileBytes() AS VOID
        USING VAR inventory := JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory,"CompatibilityForms.json")))
        VAR program := BasicProgram{}
        VAR expected := List<BYTE>{}
        expected:Add(0xFF)
        LOCAL address := 0x126E AS INT
        LOCAL number := 0 AS INT
        VAR codes := HashSet<STRING>{StringComparer.Ordinal}
        VAR names := HashSet<STRING>{StringComparer.Ordinal}
        FOREACH token AS JsonElement IN inventory:RootElement:GetProperty("tokens"):EnumerateArray()
            VAR entry := token:GetString()
            VAR separator := entry:IndexOf(' ')
            VAR hexCode := entry:Substring(0,separator)
            VAR spelling := entry:Substring(separator+1)
            Assert.True(codes:Add(hexCode),entry)
            Assert.True(names:Add(spelling),entry)
            VAR body := List<BYTE>{}
            // GWMAIN CRUNCH inserts the hidden ELSE, REM and WHILE bytes.
            IF spelling == "ELSE"
                body:Add(0x3A)
            ELSEIF spelling == "'"
                body:AddRange(<BYTE>{0x3A,0x8F})
            ENDIF
            body:AddRange(Convert.FromHexString(hexCode))
            IF spelling == "WHILE"
                body:Add(0xE9)
            ENDIF
            number++
            Assert.True(program:TryEdit(number:ToString(System.Globalization.CultureInfo.InvariantCulture)+" "+spelling))
            address += 5+body:Count
            expected:Add((BYTE)(address & 255))
            expected:Add((BYTE)(address >> 8))
            expected:Add((BYTE)(number & 255))
            expected:Add((BYTE)(number >> 8))
            expected:AddRange(body)
            expected:Add(0)
        NEXT
        Assert.Equal(182,number)
        expected:AddRange(<BYTE>{0,0,0x1A})
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".bas")
        TRY
            BasicProgramCodec.Save(program,filename,BasicProgramFormat.Tokenized)
            Assert.Equal(expected:ToArray(),File.ReadAllBytes(filename))
            VAR loaded := BasicProgramCodec.Load(filename)
            BasicProgramCodec.Save(loaded,filename,BasicProgramFormat.Tokenized)
            Assert.Equal(expected:ToArray(),File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
END CLASS
