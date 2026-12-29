param(
    [ValidateSet('Debug', 'Release')]
    [string]$Configuration = 'Release',
    [string]$CorpusPath = (Join-Path $PSScriptRoot '..\legacy\cpu-tests'),
    [switch]$Download,
    [switch]$DownloadOnly,
    [switch]$Full,
    [switch]$NoBuild
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$CorpusPath = [IO.Path]::GetFullPath($CorpusPath)

# These sister suites use the same instruction inputs and MOO 1.2 layout.
$sources = @(
    @{ Cpu = '8086'; Revision = 'b5cf1e37482db4f185964bca7804ef3c9d7a4c1f'; Version = 'v2' },
    @{ Cpu = '8088'; Revision = 'd9d99b76bad5457042fff1ac946c03901f2dc045'; Version = 'v3' }
)
$profile = if ($Full) { 'full' } else { 'minimal' }
$directories = @(
    @{ Relative = "$profile/core"; Count = 317 },
    @{ Relative = 'full/supplemental'; Count = 17 }
)

function Get-BlobHash([byte[]]$Bytes) {
    $header = [Text.Encoding]::ASCII.GetBytes("blob $($Bytes.Length)`0")
    $hash = [Security.Cryptography.SHA1]::Create()
    try {
        $null = $hash.TransformBlock($header, 0, $header.Length, $header, 0)
        $null = $hash.TransformFinalBlock($Bytes, 0, $Bytes.Length)
        return ([BitConverter]::ToString($hash.Hash)).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $hash.Dispose()
    }
}

function Get-TestFiles($Source, $Directory, $Client) {
    $relative = "$($Source.Version)/$($Directory.Relative)"
    $destination = Join-Path (Join-Path $CorpusPath $Source.Cpu) $Directory.Relative
    [IO.Directory]::CreateDirectory($destination) | Out-Null
    $uri = "https://api.github.com/repos/SingleStepTests/$($Source.Cpu)/contents/$relative" +
        "?ref=$($Source.Revision)"
    $items = Invoke-RestMethod -Uri $uri -Headers @{ 'User-Agent' = 'XsBasic-Compatibility' } -TimeoutSec 60
    $files = @($items | Where-Object { $_.type -eq 'file' -and $_.name -like '*.MOO.gz' })
    if ($files.Count -ne $Directory.Count) {
        throw "$($Source.Cpu) $relative has $($files.Count) test files, expected $($Directory.Count)."
    }
    $pending = @()
    foreach ($item in $files) {
        $target = Join-Path $destination $item.name
        if ([IO.File]::Exists($target)) {
            $bytes = [IO.File]::ReadAllBytes($target)
            if ($bytes.Length -eq $item.size -and (Get-BlobHash $bytes) -eq $item.sha) {
                continue
            }
        }
        $pending += $item
    }
    Write-Host "$($Source.Cpu) $relative - downloading $($pending.Count) of $($files.Count) files"
    for ($index = 0; $index -lt $pending.Count; $index += 12) {
        $batch = @($pending[$index..([Math]::Min($index + 11, $pending.Count - 1))])
        $requests = @()
        foreach ($item in $batch) {
            $requests += @{ Item = $item; Task = $Client.GetByteArrayAsync([string]$item.download_url) }
        }
        foreach ($request in $requests) {
            $item = $request.Item
            $bytes = $request.Task.GetAwaiter().GetResult()
            if ($bytes.Length -ne $item.size -or (Get-BlobHash $bytes) -ne $item.sha) {
                throw "Hardware test download failed integrity validation for $($item.path)."
            }
            [IO.File]::WriteAllBytes((Join-Path $destination $item.name), $bytes)
        }
        if (($index % 60) -eq 0 -or $index + 12 -ge $pending.Count) {
            Write-Host "  $([Math]::Min($index + 12, $pending.Count))/$($pending.Count)"
        }
    }
    $manifest = $files | Select-Object name, size, sha
    $manifest | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $destination 'manifest.json')
}

if ($Download -or $DownloadOnly) {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $client = [Net.Http.HttpClient]::new()
    $client.Timeout = [TimeSpan]::FromMinutes(3)
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('XsBasic-Compatibility')
    try {
        foreach ($source in $sources) {
            foreach ($directory in $directories) {
                Get-TestFiles $source $directory $client
            }
        }
    }
    finally {
        $client.Dispose()
    }
}

foreach ($source in $sources) {
    foreach ($directory in $directories) {
        $folder = Join-Path (Join-Path $CorpusPath $source.Cpu) $directory.Relative
        if (!(Test-Path -LiteralPath $folder -PathType Container)) {
            throw "Missing $folder. Run Verify-Cpu.ps1 -Download first."
        }
        $files = @(Get-ChildItem -LiteralPath $folder -Filter '*.MOO.gz' -File)
        if ($files.Count -ne $directory.Count) {
            throw "Incomplete corpus in $folder. Expected $($directory.Count) files, found $($files.Count)."
        }
    }
}
if ($DownloadOnly) { return }

$previousPath = $env:XSBASIC_CPU_CORPUS
$previousProfile = $env:XSBASIC_CPU_PROFILE
$previousFilter = $env:XSBASIC_CPU_FILTER
try {
    $env:XSBASIC_CPU_CORPUS = $CorpusPath
    $env:XSBASIC_CPU_PROFILE = $profile
    $env:XSBASIC_CPU_FILTER = $null
    $xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
    $testProject = Join-Path $projectRoot 'tests\XsBasic.Tests\XsBasic.Tests.xsproj'
    $arguments = @('test', $testProject, '-c', $Configuration,
        "-p:MSBuildUserExtensionsPath=$xsImports", '-m:1', '-p:UseSharedCompilation=false',
        '--no-restore', '--filter', 'FullyQualifiedName~HardwareCorpusTests',
        '--logger', 'console;verbosity=detailed')
    if ($NoBuild) {
        $arguments += '--no-build'
    }
    & dotnet @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "8086/8088 hardware verification failed ($LASTEXITCODE)."
    }
}
finally {
    $env:XSBASIC_CPU_CORPUS = $previousPath
    $env:XSBASIC_CPU_PROFILE = $previousProfile
    $env:XSBASIC_CPU_FILTER = $previousFilter
}
