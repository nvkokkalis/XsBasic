NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicAddress
    PUBLIC PROPERTY LineNumber AS INT AUTO GET
    PUBLIC PROPERTY TokenIndex AS INT AUTO GET
    PUBLIC PROPERTY NextItemsToSkip AS INT AUTO GET
    INTERNAL PROPERTY EntersLine AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT)
        SELF(lineNumber,tokenIndex,0,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT, nextItemsToSkip AS INT)
        SELF(lineNumber,tokenIndex,nextItemsToSkip,FALSE)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT, nextItemsToSkip AS INT, entersLine AS LOGIC)
        SELF:LineNumber := lineNumber
        SELF:TokenIndex := tokenIndex
        SELF:NextItemsToSkip := nextItemsToSkip
        SELF:EntersLine := entersLine
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicForFrame
    PUBLIC PROPERTY VariableName AS STRING AUTO GET
    PUBLIC PROPERTY Limit AS BasicValue AUTO GET
    PUBLIC PROPERTY Increment AS BasicValue AUTO GET
    PUBLIC PROPERTY Body AS BasicAddress AUTO GET

    PUBLIC CONSTRUCTOR(variableName AS STRING, limit AS BasicValue, increment AS BasicValue, body AS BasicAddress)
        SELF:VariableName := variableName
        SELF:Limit := limit
        SELF:Increment := increment
        SELF:Body := body
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicWhileFrame
    PUBLIC PROPERTY Condition AS BasicAddress AUTO GET
    PUBLIC PROPERTY Closing AS BasicAddress AUTO GET

    PUBLIC CONSTRUCTOR(condition AS BasicAddress, closing AS BasicAddress)
        SELF:Condition := condition
        SELF:Closing := closing
    END CONSTRUCTOR
END CLASS
