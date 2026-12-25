NAMESPACE XsBasic.Core

PUBLIC ENUM BasicTokenKind
    Keyword
    Identifier
    NumberLiteral
    StringLiteral
    Operator
    Separator
    Comment
    DataText
    Unknown
END ENUM

PUBLIC SEALED CLASS BasicToken
    PUBLIC PROPERTY Kind AS BasicTokenKind AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY Position AS INT AUTO GET
    PUBLIC PROPERTY Length AS INT AUTO GET

    PUBLIC CONSTRUCTOR(kind AS BasicTokenKind, text AS STRING, position AS INT, length AS INT)
        SELF:Kind := kind
        SELF:Text := text
        SELF:Position := position
        SELF:Length := length
    END CONSTRUCTOR
END CLASS
