[CmdletBinding()]
param(
    [ValidateRange(3, 99)]
    [int]$Samples = 7,
    [ValidateRange(1, 99)]
    [int]$Warmup = 3,
    [string]$Filter = '',
    [string]$OutputPath,
    [string]$BaselinePath,
    [switch]$NoBuild
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$project = Join-Path $repoRoot 'tests/XsBasic.Tests/XsBasic.Tests.xsproj'
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
$settings = @{
    XSBASIC_CPU_BENCHMARK = '1'
    XSBASIC_CPU_BENCHMARK_SAMPLES = [string]$Samples
    XSBASIC_CPU_BENCHMARK_WARMUP = [string]$Warmup
    XSBASIC_CPU_BENCHMARK_FILTER = $Filter
}
$previous = @{}
$arguments = @('test', $project, '-c', 'Release', '--no-restore', '-m:1',
    "-p:MSBuildUserExtensionsPath=$xsImports", '-p:UseSharedCompilation=false',
    '--filter', 'FullyQualifiedName~CpuPerformanceTests.MeasureReleaseWorkloads',
    '--logger', 'console;verbosity=detailed')
if ($NoBuild) {
    $arguments += '--no-build'
}

try {
    foreach ($name in $settings.Keys) {
        $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
        [Environment]::SetEnvironmentVariable($name, $settings[$name], 'Process')
    }
    $lines = & dotnet @arguments
    if ($LASTEXITCODE -ne 0) {
        $lines | Write-Host
        throw "CPU benchmark failed ($LASTEXITCODE)."
    }
}
finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}

$culture = [Globalization.CultureInfo]::InvariantCulture
$runtime = $null
$callsPerSample = $null
$results = @(foreach ($line in $lines) {
    if ($line -match '^\s*CPU-RUNTIME\|([^|]+)\|(\d+)$') {
        $runtime = $Matches[1].Trim()
        $callsPerSample = [int]$Matches[2]
    }
    elseif ($line -match '^\s*CPU-BENCH\|([^|]+)\|(\d+)\|([\d.]+)\|([\d.]+)\|([\d.]+)\|(\d+)$') {
        $work = [long]::Parse($Matches[2], $culture)
        $median = [double]::Parse($Matches[3], $culture)
        [pscustomobject]@{
            Workload = $Matches[1]
            Work = $work
            MedianMs = $median
            MinMs = [double]::Parse($Matches[4], $culture)
            MaxMs = [double]::Parse($Matches[5], $culture)
            MillionWorkPerSecond = [Math]::Round($work / ($median * 1000), 3)
            AllocatedBytes = [long]::Parse($Matches[6], $culture)
        }
    }
})
if ($results.Count -eq 0) {
    $lines | Write-Host
    throw 'No CPU benchmark results were produced.'
}

$report = [pscustomobject]@{
    Commit = (& git -C $repoRoot rev-parse --short HEAD)
    WorkingTreeModified = [bool](& git -C $repoRoot status --porcelain)
    Processor = $env:PROCESSOR_IDENTIFIER
    Runtime = $runtime
    Configuration = 'Release'
    Warmup = $Warmup
    Samples = $Samples
    CallsPerSample = $callsPerSample
    Results = $results
}
if ($OutputPath) {
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $OutputPath -Encoding UTF8
}
$report | Select-Object Commit, WorkingTreeModified, Processor, Runtime, Configuration, Warmup, Samples, CallsPerSample | Format-List
if ($BaselinePath) {
    $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json
    $comparison = @(foreach ($result in $results) {
        $prior = @($baseline.Results | Where-Object { $_.Workload -eq $result.Workload })
        if ($prior.Count -ne 1 -or $prior[0].Work -ne $result.Work) {
            throw "Baseline workload differs: $($result.Workload)"
        }
        [pscustomobject]@{
            Workload = $result.Workload
            BaselineMs = $prior[0].MedianMs
            MedianMs = $result.MedianMs
            SpeedupPercent = [Math]::Round(($prior[0].MedianMs / $result.MedianMs - 1) * 100, 1)
            AllocatedBytes = $result.AllocatedBytes
        }
    })
    $comparison | Format-Table -AutoSize
    $meanLogSpeedup = ($comparison | ForEach-Object {
        [Math]::Log($_.BaselineMs / $_.MedianMs)
    } | Measure-Object -Average).Average
    [pscustomobject]@{
        GeometricMeanSpeedupPercent = [Math]::Round(([Math]::Exp($meanLogSpeedup) - 1) * 100, 1)
        LowestSpeedupPercent = ($comparison | Measure-Object SpeedupPercent -Minimum).Minimum
    } | Format-List
}
else {
    $results | Format-Table -AutoSize
}
