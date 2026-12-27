USING System
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicVariableReference
    PUBLIC PROPERTY Name AS STRING AUTO GET
    PUBLIC PROPERTY Indices AS INT[] AUTO GET

    PUBLIC CONSTRUCTOR(name AS STRING, indices AS INT[])
        SELF:Name := name
        SELF:Indices := indices
    END CONSTRUCTOR
END CLASS
