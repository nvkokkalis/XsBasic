USING System
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD AssignJustifiedString(parser AS BasicParser, rightJustified AS LOGIC) AS VOID
        VAR target := parser:ReadReference()
        _variables:PrepareStringTarget(target,FALSE)
        parser:Require("=")
        _variables:JustifyString(target,parser:Expression(1),rightJustified)
    END METHOD

    PRIVATE METHOD AssignSubstring(parser AS BasicParser, keywordToken AS INT) AS VOID
        // The later MID$ statement reference requires an adjacent opening
        // parenthesis, even though ordinary expression syntax skips spaces.
        VAR token := parser:Tokens[keywordToken]
        IF parser:Position >= parser:Tokens:Count .OR. parser:Tokens[parser:Position]:Position != token:Position+token:Length
            THROW BasicRuntimeException{2}
        ENDIF
        parser:Require("(")
        VAR target := parser:ReadReference()
        // BISTRS LHSMID detaches a program literal before reading arguments.
        _variables:PrepareStringTarget(target,TRUE)
        parser:Require(",")
        VAR first := (INT)ReadByteArgument(parser)
        IF first == 0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR requested := 255
        IF parser:Match(",")
            requested := ReadByteArgument(parser)
        ENDIF
        parser:Require(")")
        parser:Require("=")
        _variables:ReplaceSubstring(target,first,requested,parser:Expression(1))
    END METHOD
END CLASS
