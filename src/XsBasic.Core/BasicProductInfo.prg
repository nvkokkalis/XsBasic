USING System
USING System.Reflection
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicProductInfo
    PRIVATE STATIC INITONLY _version := ReadVersion() AS STRING

    PUBLIC STATIC PROPERTY Version AS STRING => _version
    PUBLIC STATIC PROPERTY DisplayName AS STRING => "XsBasic "+_version
    PUBLIC STATIC PROPERTY StartupBanner AS STRING => DisplayName+" - GW-BASIC 3.23 compatible"

    PRIVATE STATIC METHOD ReadVersion() AS STRING
        VAR productAssembly := typeof(BasicProductInfo):Assembly
        VAR metadata := productAssembly:GetCustomAttribute<AssemblyInformationalVersionAttribute>()
        VAR releaseVersion := metadata?:InformationalVersion ?? productAssembly:GetName():Version?:ToString(3) ?? "unknown"
        // Keep prerelease labels and omit build metadata from the user-facing version.
        VAR separator := releaseVersion:IndexOf('+')
        IF separator >= 0
            RETURN releaseVersion:Substring(0,separator)
        ENDIF
        RETURN releaseVersion
    END METHOD
END CLASS
