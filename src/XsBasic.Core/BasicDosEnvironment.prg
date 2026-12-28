USING System
USING System.Collections
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// GW-BASIC ENVIRON modifies a private ordered DOS environment table. Keep
// inherited host values for child processes and project them to guest bytes
// when BASIC asks for an ENVIRON$ string.
INTERNAL SEALED CLASS BasicDosEnvironment
    PRIVATE INITONLY _entries := List<KeyValuePair<STRING,STRING>>{} AS List<KeyValuePair<STRING,STRING>>
    PRIVATE INITONLY _codePage AS BasicCodePage

    INTERNAL CONSTRUCTOR(codePage := NULL AS BasicCodePage?)
        _codePage := codePage ?? BasicCodePage.Default
        FOREACH entry AS DictionaryEntry IN Environment.GetEnvironmentVariables()
            VAR name := (STRING)entry:Key
            IF ValidName(name)
                _entries:Add(KeyValuePair<STRING,STRING>{name,(STRING)entry:Value})
            ENDIF
        NEXT
        _entries:Sort({ left,right => StringComparer.Ordinal:Compare(left:Key,right:Key) })
    END CONSTRUCTOR

    PRIVATE STATIC METHOD ValidName(name AS STRING) AS LOGIC
        IF name:Length == 0
            RETURN FALSE
        ENDIF
        FOREACH character AS CHAR IN name
            IF character <= ' ' .OR. character > '~' .OR. character == '='
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    INTERNAL METHOD SetEntry(text AS STRING) AS VOID
        VAR boundary := text:IndexOfAny(<CHAR>{' ','='})
        IF boundary < 1 .OR. text:Contains((CHAR)0)
            THROW BasicRuntimeException{5}
        ENDIF
        VAR name := text:Substring(0,boundary)
        IF !ValidName(name)
            THROW BasicRuntimeException{5}
        ENDIF
        VAR valueText := text:Substring(boundary):TrimStart(' ','=')
        VAR index := _entries:FindIndex({ item => item:Key == name })
        IF index >= 0
            _entries:RemoveAt(index)
        ENDIF
        // The DOS guide deletes an empty value or one consisting of ';'.
        IF valueText:Length > 0 .AND. valueText != ";"
            _entries:Add(KeyValuePair<STRING,STRING>{name,valueText})
        ENDIF
    END METHOD

    INTERNAL METHOD GetEntry(argument AS BasicValue) AS STRING
        IF argument:Kind == '$'
            VAR name := argument:Text
            IF !ValidName(name)
                THROW BasicRuntimeException{5}
            ENDIF
            VAR index := _entries:FindIndex({ item => item:Key == name })
            RETURN IIF(index < 0,"",ToBasicString(_entries[index]:Value))
        ENDIF
        VAR number := BasicArithmetic.IntegerValue(argument)
        IF number < 1 .OR. number > 255
            THROW BasicRuntimeException{5}
        ENDIF
        IF number > _entries:Count
            RETURN ""
        ENDIF
        VAR entry := _entries[number-1]
        RETURN ToBasicString(entry:Key+"="+entry:Value)
    END METHOD

    PRIVATE METHOD ToBasicString(text AS STRING) AS STRING
        VAR bytes := _codePage:EncodeHostText(text)
        IF bytes:Length > 255
            Array.Resize<BYTE>(REF bytes,255)
        ENDIF
        RETURN _codePage:Decode(bytes)
    END METHOD

    INTERNAL METHOD ChildEnvironment() AS Dictionary<STRING,STRING>
        VAR result := Dictionary<STRING,STRING>{IIF(OperatingSystem.IsWindows(),StringComparer.OrdinalIgnoreCase,StringComparer.Ordinal)}
        FOREACH entry AS KeyValuePair<STRING,STRING> IN _entries
            result[entry:Key] := entry:Value
        NEXT
        RETURN result
    END METHOD
END CLASS
