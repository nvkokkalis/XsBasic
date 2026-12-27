USING System
USING System.Collections.Generic
USING System.IO
USING System.Reflection
USING System.Text.Json
USING Xunit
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
                IF status != "pending" .AND. status != "deferred"
                    Assert.True(tests:GetArrayLength() > 0,entryId+" "+syntax)
                    Assert.True(form:GetProperty("evidence"):GetArrayLength() > 0,entryId+" "+syntax)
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
END CLASS
