[CmdletBinding()]
param(
    [ValidateSet('Both', 'SelfContained', 'FrameworkDependent')]
    [string]$Mode = 'Both',
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$RuntimeVersion
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$repoPrefix = $repoRoot.TrimEnd('\') + '\'
$properties = [xml](Get-Content -LiteralPath (Join-Path $repoRoot 'Directory.Build.props') -Raw)
$version = $properties.SelectSingleNode('/Project/PropertyGroup/Version').InnerText
$copyright = $properties.SelectSingleNode('/Project/PropertyGroup/Copyright').InnerText
if ($version -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$') {
    throw "Invalid release version: $version"
}
$dotnet = (Get-Command dotnet -CommandType Application | Select-Object -First 1).Source
$dotnetRoot = Split-Path -Parent $dotnet
$xsImports = Join-Path $env:USERPROFILE 'AppData\Local\Microsoft\MSBuild'
$versionRoot = Join-Path $repoRoot "artifacts\release\$version"
[IO.Directory]::CreateDirectory($versionRoot) | Out-Null
$versionRoot = (Resolve-Path -LiteralPath $versionRoot).Path
if (!$versionRoot.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Release directory is outside the repository: $versionRoot"
}
$versionPrefix = $versionRoot.TrimEnd('\') + '\'
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$stageRoot = Join-Path $versionRoot ('.stage-' + $runId)
$packageOutput = Join-Path $stageRoot 'packages'
$finalOutput = Join-Path $versionRoot $runId
[IO.Directory]::CreateDirectory($packageOutput) | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Invoke-Publish {
    param([string]$Project, [string]$OutputPath, [bool]$SelfContained)

    $arguments = @('publish', $Project, '-c', 'Release', '-r', 'win-x64',
        '--self-contained', $SelfContained.ToString().ToLowerInvariant(),
        '-o', $OutputPath, "-p:MSBuildUserExtensionsPath=$xsImports", '-m:1',
        '-p:UseSharedCompilation=false', '-p:PublishSingleFile=false', '-p:PublishTrimmed=false')
    if ($SelfContained -and $RuntimeVersion) {
        $arguments += "-p:RuntimeFrameworkVersion=$RuntimeVersion"
    }
    & $dotnet @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Publish failed for $Project (exit $LASTEXITCODE)."
    }
}

function Assert-PublishedHost {
    param([string]$Directory, [string]$AppName, [bool]$SelfContained)

    $required = @("$AppName.exe", "$AppName.dll", "$AppName.deps.json", "$AppName.runtimeconfig.json",
        'XsBasic.Core.dll', 'Fonts\README.md', 'Fonts\LICENSE-CC-BY-SA-4.0.txt',
        'Fonts\LICENSE-OFL-1.1.txt', 'Fonts\LICENSE-Unifont.txt',
        'CodePages\README.md', 'CodePages\ICU-DATA-LICENSE.txt', 'CodePages\LIBICONV-COPYING.LIB.txt',
        'CodePages\851.ucp', 'CodePages\853.ucp', 'CodePages\856.ucp', 'CodePages\868.ucp')
    if ($SelfContained) {
        $required += @('coreclr.dll', 'hostfxr.dll', 'hostpolicy.dll')
        if ($AppName -eq 'XsBasic.Desktop') {
            $required += 'System.Windows.Forms.dll'
        }
    }
    foreach ($relativePath in $required) {
        $path = Join-Path $Directory $relativePath
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Published file missing: $path"
        }
    }
    $obsoleteEditorFiles = @(Get-ChildItem -LiteralPath $Directory -File -Recurse | Where-Object Name -Match 'Scintilla|Lexilla')
    $dependencies = Get-Content -LiteralPath (Join-Path $Directory "$AppName.deps.json") -Raw
    if ($obsoleteEditorFiles.Count -gt 0 -or $dependencies -match 'Scintilla|Lexilla') {
        throw "Unexpected third-party editor components in the published $AppName."
    }
    $metadata = [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $Directory "$AppName.exe"))
    if (($metadata.ProductVersion -split '\+', 2)[0] -cne $version -or $metadata.ProductName -cne 'XsBasic') {
        throw "Published product metadata mismatch for $AppName."
    }
}

function Copy-DotNetNotices {
    param([string]$Distribution, [string]$DesktopDirectory, [string]$DesktopProject, [bool]$SelfContained)

    $noticeRoot = Join-Path $Distribution 'DotNet'
    [IO.Directory]::CreateDirectory($noticeRoot) | Out-Null
    # Both deployment modes redistribute the SDK's native application host.
    foreach ($name in @('LICENSE.txt', 'ThirdPartyNotices.txt')) {
        Copy-Item -LiteralPath (Join-Path $dotnetRoot $name) -Destination $noticeRoot
    }
    if (!$SelfContained) {
        return
    }

    $deps = Get-Content -LiteralPath (Join-Path $DesktopDirectory 'XsBasic.Desktop.deps.json') -Raw | ConvertFrom-Json
    $assetsPath = Join-Path (Split-Path -Parent $DesktopProject) 'obj\project.assets.json'
    $assets = Get-Content -LiteralPath $assetsPath -Raw | ConvertFrom-Json
    $packNames = @($deps.libraries.PSObject.Properties.Name | Where-Object { $_ -like 'runtimepack.*' })
    if ($packNames.Count -eq 0) {
        throw 'Self-contained desktop dependencies contain no runtime packs.'
    }
    foreach ($library in $packNames) {
        $packId, $packVersion = $library.Substring('runtimepack.'.Length) -split '/', 2
        $packPath = Join-Path $dotnetRoot "packs\$packId\$packVersion"
        foreach ($packageFolder in $assets.packageFolders.PSObject.Properties.Name) {
            $candidate = Join-Path $packageFolder ($packId.ToLowerInvariant() + '\' + $packVersion)
            if (Test-Path -LiteralPath $candidate -PathType Container) {
                $packPath = $candidate
                break
            }
        }
        if (!(Test-Path -LiteralPath $packPath -PathType Container)) {
            throw "Cannot find restored runtime pack $packId $packVersion."
        }
        $notices = @(Get-ChildItem -LiteralPath $packPath -File | Where-Object {
            $_.Name -match '^(LICENSE(?:\.txt)?|THIRD[-_ ]?PARTY[-_ ]?NOTICES(?:\.txt)?)$'
        })
        if (!($notices | Where-Object Name -Match '^LICENSE')) {
            throw "Runtime pack license missing: $packId $packVersion"
        }
        $destination = Join-Path $noticeRoot "$packId\$packVersion"
        [IO.Directory]::CreateDirectory($destination) | Out-Null
        foreach ($notice in $notices) {
            Copy-Item -LiteralPath $notice.FullName -Destination $destination
        }
    }
}

function Write-QuickStart {
    param([string]$Distribution, [bool]$SelfContained)

    $runtime = if ($SelfContained) {
        'This self-contained Windows x64 build includes the .NET runtime.'
    } else {
        'This Windows x64 build requires the .NET 10 Desktop Runtime (x64). https://dotnet.microsoft.com/en-us/download/dotnet/10.0'
    }
    $lines = @(
        "XsBasic $version - GW-BASIC 3.23 compatible",
        $copyright,
        '', $runtime, '',
        'Extract the complete ZIP and open Desktop\XsBasic.Desktop.exe.',
        'From PowerShell in this folder, run:',
        '  .\Desktop\XsBasic.Desktop.exe .\examples\SHOWCASE.BAS',
        '  .\CLI\XsBasic.Cli.exe --version',
        '  .\CLI\XsBasic.Cli.exe --list-codepages',
        '  .\CLI\XsBasic.Cli.exe --codepage 737 .\program.bas',
        '', 'At the BASIC prompt, enter:',
        '  10 PRINT "HELLO FROM XSBASIC!"',
        '  RUN',
        '', 'Click Edit Source... or press Ctrl+Shift+E to edit the current program.',
        'Use SYSTEM to exit. See CHANGELOG.md for the release features.',
        'See LICENSE, THIRD-PARTY-NOTICES.md and the bundled license directories.'
    )
    [IO.File]::WriteAllLines((Join-Path $Distribution 'README.txt'), $lines, [Text.UTF8Encoding]::new($false))
}

$variants = switch ($Mode) {
    'Both' { 'self-contained', 'framework-dependent' }
    'SelfContained' { 'self-contained' }
    'FrameworkDependent' { 'framework-dependent' }
}
$cliProject = Join-Path $repoRoot 'src\XsBasic.Cli\XsBasic.Cli.xsproj'
$desktopProject = Join-Path $repoRoot 'src\XsBasic.Desktop\XsBasic.Desktop.xsproj'
$completed = $false
try {
    foreach ($variant in $variants) {
        Write-Host "Publishing XsBasic $version ($variant, win-x64)"
        $selfContained = $variant -eq 'self-contained'
        $distribution = Join-Path $stageRoot $variant
        $desktopDirectory = Join-Path $distribution 'Desktop'
        $cliDirectory = Join-Path $distribution 'CLI'
        Invoke-Publish $cliProject $cliDirectory $selfContained
        Invoke-Publish $desktopProject $desktopDirectory $selfContained
        Assert-PublishedHost $cliDirectory 'XsBasic.Cli' $selfContained
        Assert-PublishedHost $desktopDirectory 'XsBasic.Desktop' $selfContained

        $reportedVersion = @(& (Join-Path $cliDirectory 'XsBasic.Cli.exe') --version)
        if ($LASTEXITCODE -ne 0 -or $reportedVersion.Count -ne 1 -or $reportedVersion[0] -cne "XsBasic $version") {
            throw "Unexpected published CLI version: $reportedVersion"
        }
        foreach ($name in @('LICENSE', 'THIRD-PARTY-NOTICES.md', 'CHANGELOG.md')) {
            Copy-Item -LiteralPath (Join-Path $repoRoot $name) -Destination $distribution
        }
        Copy-Item -LiteralPath (Join-Path $repoRoot 'examples') -Destination $distribution -Recurse
        Write-QuickStart $distribution $selfContained
        Copy-DotNetNotices $distribution $desktopDirectory $desktopProject $selfContained

        $zip = Join-Path $packageOutput "XsBasic-$version-win-x64-$variant.zip"
        [IO.Compression.ZipFile]::CreateFromDirectory($distribution, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
        Write-Host ('Created {0} ({1:N1} MiB)' -f [IO.Path]::GetFileName($zip), ((Get-Item -LiteralPath $zip).Length / 1MB))
    }

    $hashes = @(Get-ChildItem -LiteralPath $packageOutput -File -Filter '*.zip' | Sort-Object Name | ForEach-Object {
        $hash = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        "$hash  $($_.Name)"
    })
    [IO.File]::WriteAllLines((Join-Path $packageOutput 'SHA256SUMS.txt'), $hashes, [Text.Encoding]::ASCII)

    $resolvedStage = (Resolve-Path -LiteralPath $stageRoot).Path
    $resolvedPackages = (Resolve-Path -LiteralPath $packageOutput).Path
    if (!$resolvedStage.StartsWith($versionPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        !$resolvedPackages.StartsWith(($resolvedStage.TrimEnd('\') + '\'), [StringComparison]::OrdinalIgnoreCase) -or
        !([IO.Path]::GetFullPath($finalOutput)).StartsWith($versionPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Invalid release staging or output directory.'
    }
    [IO.Directory]::Move($resolvedPackages, $finalOutput)
    $completed = $true
    Write-Host "Release packages and SHA-256 checksums are ready in $finalOutput"
} finally {
    if ($completed) {
        $resolvedStage = (Resolve-Path -LiteralPath $stageRoot).Path
        if (!$resolvedStage.StartsWith($versionPrefix, [StringComparison]::OrdinalIgnoreCase) -or
            [IO.Path]::GetFileName($resolvedStage) -ne ('.stage-' + $runId)) {
            throw "Invalid release staging directory: $resolvedStage"
        }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    } else {
        Write-Host "Release staging retained in $stageRoot for inspection."
    }
}
