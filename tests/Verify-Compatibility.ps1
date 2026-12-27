[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release', 'Both')]
    [string]$Configuration = 'Both',
    [switch]$NoRestore
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$fixtureRoot = Join-Path $PSScriptRoot 'Fixtures'
$xsImports = Join-Path $env:USERPROFILE 'AppData\Local\Microsoft\MSBuild'
$configurations = if ($Configuration -eq 'Both') { @('Debug', 'Release') } else { @($Configuration) }

function Invoke-DotnetChecked {
    param([string[]]$Arguments)
    & dotnet @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet $($Arguments[0]) failed with exit code $LASTEXITCODE."
    }
}

function Join-WindowsArguments {
    param([string[]]$Arguments)
    # ProcessStartInfo.ArgumentList is unavailable in Windows PowerShell 5.1.
    # Quote each argument for Windows executable argument parsing.
    $quoted = foreach ($argument in $Arguments) {
        '"' + ($argument -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }
    return ($quoted -join ' ')
}

function Invoke-Interpreter {
    param(
        [string]$Executable,
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [string]$InputText = '',
        [hashtable]$EnvironmentEntries = @{}
    )
    $settings = New-Object System.Diagnostics.ProcessStartInfo
    $settings.FileName = $Executable
    $settings.Arguments = Join-WindowsArguments $Arguments
    $settings.WorkingDirectory = $WorkingDirectory
    $settings.UseShellExecute = $false
    $settings.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $settings.CreateNoWindow = $true
    $settings.RedirectStandardInput = $true
    $settings.RedirectStandardOutput = $true
    $settings.RedirectStandardError = $true
    foreach ($entryName in $EnvironmentEntries.Keys) {
        $settings.EnvironmentVariables[$entryName] = [string]$EnvironmentEntries[$entryName]
    }
    $process = [System.Diagnostics.Process]::Start($settings)
    try {
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = $process.StandardError.ReadToEndAsync()
        if ($InputText.Length -gt 0) {
            $process.StandardInput.Write($InputText)
        }
        $process.StandardInput.Close()
        if (!$process.WaitForExit(30000)) {
            $process.Kill()
            $process.WaitForExit()
            throw "$([IO.Path]::GetFileName($Executable)) timed out in $WorkingDirectory."
        }
        $outputText = $outputTask.GetAwaiter().GetResult()
        $errorText = $errorTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0 -or $errorText.Length -ne 0) {
            throw "Interpreter failed in $WorkingDirectory (exit $($process.ExitCode)). Output: $outputText $errorText"
        }
        return $outputText
    } finally {
        if (!$process.HasExited) {
            $process.Kill()
            $process.WaitForExit()
        }
        $process.Dispose()
    }
}

function Assert-FileBytes {
    param([string]$Path, [byte[]]$Expected)
    $actual = [IO.File]::ReadAllBytes($Path)
    if ([Convert]::ToBase64String($actual) -cne [Convert]::ToBase64String($Expected)) {
        throw "Unexpected bytes in $Path. Actual: $([BitConverter]::ToString($actual))"
    }
}

function Convert-FixtureFormats {
    param([string]$Cli, [string]$Source, [string]$Destination)
    [IO.Directory]::CreateDirectory($Destination) | Out-Null
    $ascii = Join-Path $Destination 'ASCII.BAS'
    $tokenized = Join-Path $Destination 'TOKEN.BAS'
    $protected = Join-Path $Destination 'PROT.BAS'
    Copy-Item -LiteralPath $Source -Destination $ascii
    $commands = "LOAD `"ASCII.BAS`"`r`nSAVE `"TOKEN.BAS`"`r`nSAVE `"PROT.BAS`",P`r`nSYSTEM`r`n"
    Invoke-Interpreter -Executable $Cli -Arguments @('--sound', 'off') -WorkingDirectory $Destination -InputText $commands | Out-Null
    if ([IO.File]::ReadAllBytes($tokenized)[0] -ne 255 -or [IO.File]::ReadAllBytes($protected)[0] -ne 254) {
        throw "Incorrect program format headers in $Destination."
    }
    return @{ ASCII = $ascii; FF = $tokenized; FE = $protected }
}

function Invoke-Fixture {
    param(
        [string]$Executable,
        [string]$Program,
        [string]$CaseDirectory,
        [string[]]$Arguments,
        [string]$ExpectedSpool,
        [hashtable]$EnvironmentEntries = @{}
    )
    [IO.Directory]::CreateDirectory($CaseDirectory) | Out-Null
    $spool = Join-Path $CaseDirectory 'OUTPUT.PRN'
    $hostArguments = @($Program, '--printer', $spool, '--sound', 'off')
    if ($Arguments.Count -gt 0) {
        $hostArguments += $Arguments
    }
    Invoke-Interpreter -Executable $Executable -Arguments $hostArguments -WorkingDirectory $CaseDirectory -EnvironmentEntries $EnvironmentEntries | Out-Null
    Assert-FileBytes $spool ([Text.Encoding]::ASCII.GetBytes($ExpectedSpool))
}

$inventory = Get-Content -LiteralPath (Join-Path $repoRoot 'docs\compatibility-forms.json') -Raw | ConvertFrom-Json
$formCount = 0
$standardCount = 0
foreach ($entry in $inventory.entries) {
    foreach ($form in $entry.forms) {
        $formCount++
        if ($entry.scope -eq 'standard') {
            $standardCount++
            if ($form.status -notin @('verified', 'modeled', 'awaiting-reference') -or !$form.tests -or !$form.evidence) {
                throw "Incomplete reference coverage: $($entry.id) $($form.syntax)"
            }
        }
    }
}
Write-Host "Reference inventory: $standardCount standard forms, $formCount total forms."

$runRoot = Join-Path $repoRoot ('.phase8-verify-' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($runRoot) | Out-Null
$completed = $false
$processRuns = 0
try {
    foreach ($config in $configurations) {
        Write-Host "`nBuilding and testing $config"
        $buildArguments = @('build', (Join-Path $repoRoot 'XsBasic.sln'), '-c', $config,
            "-p:MSBuildUserExtensionsPath=$xsImports", '-m:1', '-p:UseSharedCompilation=false')
        if ($NoRestore) {
            $buildArguments += '--no-restore'
        }
        Invoke-DotnetChecked $buildArguments
        Invoke-DotnetChecked @('test', (Join-Path $repoRoot 'XsBasic.sln'), '-c', $config,
            "-p:MSBuildUserExtensionsPath=$xsImports", '-m:1', '--no-build', '--no-restore',
            '--logger', 'console;verbosity=minimal')

        $configRoot = Join-Path $runRoot $config
        [IO.Directory]::CreateDirectory($configRoot) | Out-Null
        $cli = Join-Path $repoRoot "src\XsBasic.Cli\bin\$config\net10.0\XsBasic.Cli.exe"
        $desktop = Join-Path $repoRoot "src\XsBasic.Desktop\bin\$config\net10.0-windows\XsBasic.Desktop.exe"
        $encodings = @{}
        foreach ($fixture in @('Phase5Language', 'Phase6Files', 'Phase6Next', 'Phase7Devices', 'Phase8Profiles')) {
            $encodings[$fixture] = Convert-FixtureFormats $cli (Join-Path $fixtureRoot "$fixture.bas") (Join-Path $configRoot $fixture)
        }

        foreach ($hostName in @('CLI', 'Desktop')) {
            $executable = if ($hostName -eq 'CLI') { $cli } else { $desktop }
            foreach ($format in @('ASCII', 'FF', 'FE')) {
                $casePrefix = "$hostName-$format"
                foreach ($mathMode in @('SINGLE', 'DOUBLE')) {
                    $mathArguments = if ($mathMode -eq 'DOUBLE') { @('/D') } else { @() }
                    Invoke-Fixture $executable $encodings.Phase5Language[$format] (Join-Path $configRoot "$casePrefix-$mathMode") $mathArguments "PHASE5 $mathMode`r`n0.02`r`nAAABBAAA`r`n .5`r`n"
                    $processRuns++
                }

                $fileCase = Join-Path $configRoot "$casePrefix-files"
                [IO.Directory]::CreateDirectory($fileCase) | Out-Null
                Copy-Item -LiteralPath $encodings.Phase6Next[$format] -Destination (Join-Path $fileCase 'NEXT.BAS')
                Invoke-Fixture $executable $encodings.Phase6Files[$format] $fileCase @('--mount', "A=$fileCase", '--drive', 'A', '--shell', $env:ComSpec, '/F:4', '/S:256') "PHASE6 OK`r`n"
                Assert-FileBytes (Join-Path $fileCase 'WORK\TEXT.DAT') ([Text.Encoding]::ASCII.GetBytes("`"A,B`",123`r`n 1.25`r`n" + [char]26))
                Assert-FileBytes (Join-Path $fileCase 'WORK\REC.DAT') ([byte[]](0,0,0,0,0,0,0,0,65,88,32,32,32,32,32,90))
                foreach ($absent in @('SEQ.DAT', 'TEMP', 'EMPTY')) {
                    if (Test-Path -LiteralPath (Join-Path $fileCase "WORK\$absent")) {
                        throw "Unexpected remaining Phase 6 file or directory: $absent."
                    }
                }
                $processRuns++

                Invoke-Fixture $executable $encodings.Phase7Devices[$format] (Join-Path $configRoot "$casePrefix-devices") @('--com1', 'loopback', '--com2', 'loopback', '/C:16') "PHASE7 OK`r`n"
                $processRuns++

                foreach ($profileName in @('mda', 'cga', 'ega', 'ega-mono')) {
                    $capacities = if ($profileName -like 'ega*') { @(64, 128, 256) } else { @(0) }
                    foreach ($capacity in $capacities) {
                        $videoArguments = @('--video', $profileName)
                        if ($capacity -ne 0) {
                            $videoArguments += @('--video-memory', [string]$capacity)
                        }
                        $environmentEntries = @{ XS_PHASE8_PROFILE = $profileName; XS_PHASE8_KIB = [string]$capacity }
                        Invoke-Fixture $executable $encodings.Phase8Profiles[$format] (Join-Path $configRoot "$casePrefix-$profileName-$capacity") $videoArguments "PHASE8 PROFILE OK`r`n" $environmentEntries
                        $processRuns++
                    }
                }
                Write-Host "$config $hostName $format passed language, file, device and eight profile runs."
            }
        }

        $redirectCase = Join-Path $configRoot 'redirected'
        [IO.Directory]::CreateDirectory($redirectCase) | Out-Null
        $redirectProgram = Join-Path $redirectCase 'START.BAS'
        [IO.File]::WriteAllText($redirectProgram, "10 IF FRE(0)>3000 OR EOF(0)<>0 THEN ERROR 5`r`n20 PRINT INPUT`$(2);`r`n30 IF EOF(0)<>-1 THEN ERROR 5`r`n40 SYSTEM`r`n")
        $actualOutput = Invoke-Interpreter $cli @((Join-Path $redirectCase 'START'), '/M:8001', '--sound', 'off') $redirectCase ('AB' + [char]26 + 'IGNORED')
        if ($actualOutput -cne 'AB') {
            throw "Unexpected redirected input result: $actualOutput"
        }
        $processRuns++
        Write-Host "$config omitted BAS extension, /M and redirected Ctrl+Z/EOF passed."
    }
    $completed = $true
    Write-Host "`nAcceptance passed: $processRuns actual interpreter process runs, in addition to the test suites and fixture encoding."
} finally {
    if ($completed) {
        $resolvedRunRoot = (Resolve-Path -LiteralPath $runRoot).Path
        $repoPrefix = $repoRoot.TrimEnd('\') + '\'
        if (!$resolvedRunRoot.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
            [IO.Path]::GetFileName($resolvedRunRoot) -notlike '.phase8-verify-*') {
            throw "Refusing to remove a directory outside the verification workspace: $resolvedRunRoot"
        }
        Remove-Item -LiteralPath $resolvedRunRoot -Recurse -Force
    } else {
        Write-Host "Verification artifacts retained in $runRoot."
    }
}
