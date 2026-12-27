USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicVariables
    PRIVATE INITONLY _values := Dictionary<STRING,BasicValue>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,BasicValue>
    PRIVATE INITONLY _arrays := Dictionary<STRING,BasicArrayStorage>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,BasicArrayStorage>
    PRIVATE INITONLY _defaults := <CHAR>{'!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!','!'} AS CHAR[]
    PRIVATE _arrayBase AS INT
    PRIVATE _baseLocked AS LOGIC

    INTERNAL METHOD Key(name AS STRING) AS STRING
        IF name:Length == 0
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        VAR first := Char.ToUpperInvariant(name[0])
        IF first < 'A' .OR. first > 'Z'
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        VAR suffix := IIF("$%!#":Contains(name[name:Length-1]),name[name:Length-1],_defaults[(INT)first-(INT)'A'])
        VAR bare := name:TrimEnd('$','%','!','#')
        RETURN bare:Substring(0,Math.Min(40,bare:Length))+suffix:ToString()
    END METHOD

    PUBLIC METHOD DefineType(first AS CHAR, last AS CHAR, kind AS CHAR) AS VOID
        IF first < 'A' .OR. last > 'Z' .OR. first > last
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        FOR VAR index := (INT)first-(INT)'A' UPTO (INT)last-(INT)'A'
            _defaults[index] := kind
        NEXT
    END METHOD

    PUBLIC METHOD OptionBase(lower AS INT) AS VOID
        IF lower != 0 .AND. lower != 1
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        IF _baseLocked .AND. lower != _arrayBase
            THROW BasicRuntimeException{"Duplicate definition"}
        ENDIF
        _arrayBase := lower
        _baseLocked := TRUE
    END METHOD

    PUBLIC METHOD GetValue(name AS STRING) AS BasicValue
        RETURN GetValue(BasicVariableReference{name,Array.Empty<INT>()})
    END METHOD

    PUBLIC METHOD GetValue(reference AS BasicVariableReference) AS BasicValue
        VAR k := Key(reference:Name)
        IF reference:Indices:Length > 0
            RETURN ResolveArray(k,reference:Indices:Length):GetValue(reference:Indices)
        ENDIF
        IF !_values:TryGetValue(k,OUT VAR value)
            value := IIF(k:EndsWith("$"),BasicValue{""},BasicValue{0,k[k:Length-1]})
            _values[k] := value
        ENDIF
        RETURN value
    END METHOD

    PUBLIC METHOD SetValue(name AS STRING, value AS BasicValue) AS VOID
        SetValue(BasicVariableReference{name,Array.Empty<INT>()},value)
    END METHOD

    PUBLIC METHOD SetValue(reference AS BasicVariableReference, value AS BasicValue) AS VOID
        VAR k := Key(reference:Name)
        VAR kind := k[k:Length-1]
        LOCAL converted AS BasicValue
        IF kind == '$'
            IF value:Kind != '$'
                THROW BasicRuntimeException{"Type mismatch"}
            ENDIF
            converted := value
        ELSE
            converted := BasicArithmetic.NumberValue(value,kind)
        ENDIF
        IF reference:Indices:Length > 0
            ResolveArray(k,reference:Indices:Length):SetValue(reference:Indices,converted)
        ELSE
            _values[k] := converted
        ENDIF
    END METHOD

    PRIVATE METHOD ResolveArray(k AS STRING, rank AS INT) AS BasicArrayStorage
        IF !_arrays:TryGetValue(k,OUT VAR storage)
            VAR limits := INT[]{rank}
            Array.Fill(limits,10)
            Dimension(BasicVariableReference{k,limits})
            storage := _arrays[k]
        ENDIF
        RETURN storage
    END METHOD

    INTERNAL METHOD ExistingArray(name AS STRING) AS BasicArrayStorage
        IF !_arrays:TryGetValue(Key(name),OUT VAR storage)
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN storage
    END METHOD

    PUBLIC METHOD Dimension(reference AS BasicVariableReference) AS VOID
        IF reference:Indices:Length == 0
            RETURN
        ENDIF
        VAR k := Key(reference:Name)
        IF _arrays:ContainsKey(k)
            THROW BasicRuntimeException{"Duplicate definition"}
        ENDIF
        _arrays[k] := BasicArrayStorage{reference:Indices,_arrayBase,k[k:Length-1]}
        _baseLocked := TRUE
    END METHOD

    PUBLIC METHOD Erase(name AS STRING) AS VOID
        IF !_arrays:Remove(Key(name))
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
    END METHOD

    PUBLIC METHOD Swap(left AS BasicVariableReference, right AS BasicVariableReference) AS VOID
        VAR k := Key(right:Name)
        VAR existed := IIF(right:Indices:Length > 0,_arrays:ContainsKey(k),_values:ContainsKey(k))
        VAR first := GetValue(left)
        VAR second := GetValue(right)
        IF !existed
            THROW BasicRuntimeException{"Illegal function call"}
        ENDIF
        IF first:Kind != second:Kind
            THROW BasicRuntimeException{"Type mismatch"}
        ENDIF
        SetValue(left,second)
        SetValue(right,first)
    END METHOD

    PUBLIC METHOD Clear() AS VOID
        _values:Clear()
        _arrays:Clear()
        Array.Fill(_defaults,'!')
        _arrayBase := 0
        _baseLocked := FALSE
    END METHOD
END CLASS
