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
$releaseVersion = ([xml](Get-Content -LiteralPath (Join-Path $repoRoot 'Directory.Build.props') -Raw)).SelectSingleNode('/Project/PropertyGroup/Version').InnerText
$displayName = "XsBasic $releaseVersion"
$startupBanner = "$displayName - GW-BASIC 3.23 compatible"
# Keep the historical LF-CR-LF, CP437 edit and DOS EOF bytes independent
# of the interpreter's own ASCII serializer and Git text conversion.
$continuationHex = (Get-Content -LiteralPath (Join-Path $fixtureRoot 'Phase11Continuation.hex') -Raw) -replace '\s', ''
$continuationBytes = [byte[]]$(for ($index = 0; $index -lt $continuationHex.Length; $index += 2) {
    [Convert]::ToByte($continuationHex.Substring($index, 2), 16)
})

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
        [hashtable]$EnvironmentEntries = @{},
        [byte[]]$InputBytes,
        [byte[]]$ExpectedOutputBytes,
        [int]$ExpectedExitCode = 0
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
    $outputBuffer = New-Object System.IO.MemoryStream
    try {
        $outputTask = $process.StandardOutput.BaseStream.CopyToAsync($outputBuffer)
        $errorTask = $process.StandardError.ReadToEndAsync()
        if ($null -eq $InputBytes) {
            $InputBytes = [Text.Encoding]::GetEncoding(437).GetBytes($InputText)
        }
        if ($InputBytes.Length -gt 0) {
            $process.StandardInput.BaseStream.Write($InputBytes, 0, $InputBytes.Length)
        }
        $process.StandardInput.Close()
        if (!$process.WaitForExit(30000)) {
            $process.Kill()
            $process.WaitForExit()
            throw "$([IO.Path]::GetFileName($Executable)) timed out in $WorkingDirectory."
        }
        $outputTask.GetAwaiter().GetResult() | Out-Null
        $actualBytes = $outputBuffer.ToArray()
        $outputText = [Text.Encoding]::GetEncoding(437).GetString($actualBytes)
        $errorText = $errorTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne $ExpectedExitCode -or $errorText.Length -ne 0) {
            throw "Interpreter failed in $WorkingDirectory (exit $($process.ExitCode)). Output: $outputText $errorText"
        }
        if ($null -ne $ExpectedOutputBytes -and
            [Convert]::ToBase64String($actualBytes) -cne [Convert]::ToBase64String($ExpectedOutputBytes)) {
            throw "Unexpected redirected bytes in $WorkingDirectory. Actual: $([BitConverter]::ToString($actualBytes))"
        }
        return $outputText
    } finally {
        if (!$process.HasExited) {
            $process.Kill()
            $process.WaitForExit()
        }
        $process.Dispose()
        $outputBuffer.Dispose()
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
    param([string]$Cli, [string]$Source, [string]$Destination, [string[]]$Arguments = @())
    [IO.Directory]::CreateDirectory($Destination) | Out-Null
    $ascii = Join-Path $Destination 'ASCII.BAS'
    $tokenized = Join-Path $Destination 'TOKEN.BAS'
    $protected = Join-Path $Destination 'PROT.BAS'
    Copy-Item -LiteralPath $Source -Destination $ascii
    $commands = "LOAD `"ASCII.BAS`"`r`nSAVE `"TOKEN.BAS`"`r`nSAVE `"PROT.BAS`",P`r`nSYSTEM`r`n"
    Invoke-Interpreter -Executable $Cli -Arguments (@('--sound', 'off') + $Arguments) -WorkingDirectory $Destination -InputText $commands | Out-Null
    if ([IO.File]::ReadAllBytes($tokenized)[0] -ne 255 -or [IO.File]::ReadAllBytes($protected)[0] -ne 254) {
        throw "Incorrect program format headers in $Destination."
    }
    return @{ ASCII = $ascii; FF = $tokenized; FE = $protected }
}

# The first DATA line contains independently specified bytes and byte values.
# This keeps Greek fixtures reproducible even for CP851, which is absent
# from the Windows encoding provider used by PowerShell 5.1.
function New-CodePageFixture {
    param([string]$Template, [string]$Destination, [byte[]]$Text, [byte[]]$Lower, [byte[]]$Upper)
    $ascii = [Text.Encoding]::ASCII
    $source = [IO.File]::ReadAllText($Template, $ascii)
    $body = $source.Substring($source.IndexOf("`n") + 1) -replace '\r?\n', "`r`n"
    $header = [byte[]]($ascii.GetBytes('10 DATA "') + $Text +
        $ascii.GetBytes('",' + ($Text -join ',') + ',"') + $Lower +
        $ascii.GetBytes('",' + ($Upper -join ',') + "`r`n"))
    [IO.File]::WriteAllBytes($Destination, [byte[]]($header + $ascii.GetBytes($body)))
}

function Invoke-Fixture {
    param(
        [string]$Executable,
        [string]$Program,
        [string]$CaseDirectory,
        [string[]]$Arguments,
        [string]$ExpectedSpool,
        [hashtable]$EnvironmentEntries = @{},
        [string]$ExpectedOutputContains = '',
        [byte[]]$ExpectedSpoolBytes
    )
    [IO.Directory]::CreateDirectory($CaseDirectory) | Out-Null
    $spool = Join-Path $CaseDirectory 'OUTPUT.PRN'
    $hostArguments = @($Program, '--printer', $spool, '--sound', 'off')
    if ($Arguments.Count -gt 0) {
        $hostArguments += $Arguments
    }
    $actualOutput = Invoke-Interpreter -Executable $Executable -Arguments $hostArguments -WorkingDirectory $CaseDirectory -EnvironmentEntries $EnvironmentEntries
    if ($ExpectedOutputContains -and !$actualOutput.Contains($ExpectedOutputContains)) {
        throw "Expected stdout text absent in $CaseDirectory. Output: $actualOutput"
    }
    if ($null -eq $ExpectedSpoolBytes) {
        $ExpectedSpoolBytes = [Text.Encoding]::ASCII.GetBytes($ExpectedSpool)
    }
    Assert-FileBytes $spool $ExpectedSpoolBytes
}

function Assert-ReferenceHeadingCatalog {
    param($Inventory, [string]$ReferencePath)
    if (!(Test-Path -LiteralPath $ReferencePath -PathType Leaf)) {
        Write-Host 'Local PC-BASIC HTML is unavailable. Checking the committed inventory and test links.'
        return
    }
    $html = Get-Content -LiteralPath $ReferencePath -Raw -Encoding UTF8
    foreach ($kind in @('statement', 'function')) {
        $sectionPattern = '(?is)<h3[^>]*\bid="' + $kind + 's"[^>]*>[\s\S]*?(?=<h[1-3](?:\s|>))'
        $section = [regex]::Match($html, $sectionPattern)
        if (!$section.Success) {
            throw "Could not locate the $kind section in the local reference."
        }
        $headings = @([regex]::Matches($section.Value, '(?i)<h4[^>]*\bid="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        $ids = @($Inventory.entries | Where-Object kind -eq $kind | ForEach-Object id)
        $differences = @(Compare-Object -ReferenceObject $headings -DifferenceObject $ids -CaseSensitive)
        if ($headings.Count -ne $ids.Count -or $differences.Count -ne 0) {
            throw "Reference $kind heading mismatch: $($differences | Out-String)"
        }
        Write-Host "Reference $kind headings match all $($headings.Count) inventory entries."
    }
}

$inventory = Get-Content -LiteralPath (Join-Path $repoRoot 'docs\compatibility-forms.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-ReferenceHeadingCatalog $inventory (Join-Path $repoRoot 'legacy\references\PC-BASIC_documentation.html')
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

$runRoot = Join-Path $repoRoot ('.compatibility-verify-' + [Guid]::NewGuid().ToString('N'))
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
        Invoke-Interpreter $cli @('--version') $configRoot -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes("$displayName`r`n")) | Out-Null
        $processRuns++
        $encodings = @{}
        foreach ($fixture in @('Phase5Language', 'Phase6Files', 'Phase6Next', 'Phase7Devices', 'Phase8Profiles', 'Phase9Corrections', 'Phase10Corrections', 'Phase11Corrections', 'Phase12Corrections', 'Phase13Corrections', 'Phase14Corrections', 'Phase15Corrections', 'Phase18Machine')) {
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
                $shellOutput = if ($hostName -eq 'CLI') { 'PHASE6 SHELL' } else { '' }
                Invoke-Fixture $executable $encodings.Phase6Files[$format] $fileCase @('--mount', "A=$fileCase", '--drive', 'A', '--shell', $env:ComSpec, '/F:4', '/S:256') "PHASE6 OK`r`n" -ExpectedOutputContains $shellOutput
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

                $correctionCase = Join-Path $configRoot "$casePrefix-corrections"
                [IO.Directory]::CreateDirectory($correctionCase) | Out-Null
                Invoke-Fixture $executable $encodings.Phase9Corrections[$format] $correctionCase @('--mount', "A=$correctionCase", '--drive', 'A', '--com1', 'loopback', '/C:16', '/S:256') "PHASE9 OK`r`n"
                Assert-FileBytes (Join-Path $correctionCase 'REC9.DAT') ([byte[]](@(0) * 200 + @(65) * 200))
                $processRuns++

                # The input image has no logical EOF after the declared
                # payload. Its final two bytes must be ignored by BLOAD.
                $memoryImage = [byte[]](253,0,128,100,0,6,0,65,26,66,13,10,255)
                $expectedBinarySpool = [byte[]]($memoryImage + [Text.Encoding]::ASCII.GetBytes("PHASE10 OK`r`n"))
                foreach ($profileName in @('ega', 'cga')) {
                    $transferCase = Join-Path $configRoot "$casePrefix-phase10-$profileName"
                    [IO.Directory]::CreateDirectory($transferCase) | Out-Null
                    [IO.File]::WriteAllBytes((Join-Path $transferCase 'TAIL10.BAS'), [byte[]]($memoryImage + @(99,100)))
                    Invoke-Fixture $executable $encodings.Phase10Corrections[$format] $transferCase @('--mount', "A=$transferCase", '--drive', 'A', '--video', $profileName) '' -ExpectedSpoolBytes $expectedBinarySpool
                    Assert-FileBytes (Join-Path $transferCase 'COPY10.BAS') ([byte[]]($memoryImage + @(26)))
                    $processRuns++

                    $editorCase = Join-Path $configRoot "$casePrefix-phase11-$profileName"
                    [IO.Directory]::CreateDirectory($editorCase) | Out-Null
                    [IO.File]::WriteAllBytes((Join-Path $editorCase 'NEXT11.BAS'), $continuationBytes)
                    Invoke-Fixture $executable $encodings.Phase11Corrections[$format] $editorCase @('--mount', "A=$editorCase", '--drive', 'A', '--video', $profileName, '--com1', 'loopback', '/C:4') "PHASE11 OK`r`n"
                    Assert-FileBytes (Join-Path $editorCase 'NEXT11.BAS') $continuationBytes
                    $processRuns++

                    $languageCase = Join-Path $configRoot "$casePrefix-phase12-$profileName"
                    Invoke-Fixture $executable $encodings.Phase12Corrections[$format] $languageCase @('--video', $profileName) "PHASE12 OK`r`n"
                    $processRuns++

                    $dosCase = Join-Path $configRoot "$casePrefix-phase13-$profileName"
                    $dosEncoding = [Text.Encoding]::GetEncoding(437)
                    $renamedName = $dosEncoding.GetString([byte[]](153)) + '.DAT'
                    $extendedName = $dosEncoding.GetString([byte[]](255)) + 'X.DAT'
                    $dosListing = if ($hostName -eq 'CLI') { $dosEncoding.GetString([byte[]](153)).PadRight(8) + '.DAT' } else { '' }
                    Invoke-Fixture $executable $encodings.Phase13Corrections[$format] $dosCase @('--mount', "A=$dosCase", '--drive', 'A', '--video', $profileName) "PHASE13 OK`r`n" -ExpectedOutputContains $dosListing
                    $dosFolder = Join-Path $dosCase 'P13WORK'
                    Assert-FileBytes (Join-Path $dosFolder $renamedName) ([byte[]](69, 26))
                    Assert-FileBytes (Join-Path $dosFolder $extendedName) ([byte[]](70, 70, 26))
                    Assert-FileBytes (Join-Path $dosFolder 'A1.TMP') ([byte[]](65, 26))
                    Assert-FileBytes (Join-Path $dosFolder 'Z1.TMP') ([byte[]](90, 26))
                    if ([IO.Directory]::GetFileSystemEntries($dosFolder).Count -ne 4) {
                        throw "Unexpected Phase 13 directory entries in $dosFolder."
                    }
                    $processRuns++

                    $evaluationCase = Join-Path $configRoot "$casePrefix-phase14-$profileName"
                    Invoke-Fixture $executable $encodings.Phase14Corrections[$format] $evaluationCase @('--mount', "A=$evaluationCase", '--drive', 'A', '--video', $profileName) "PHASE14 OK`r`n"
                    Assert-FileBytes (Join-Path $evaluationCase 'NUM14.DAT') ([byte[]]([Text.Encoding]::ASCII.GetBytes("11,22`r`n") + @(26)))
                    Assert-FileBytes (Join-Path $evaluationCase 'LINE14.DAT') ([byte[]]([Text.Encoding]::ASCII.GetBytes("FIRST`r`nSECOND`r`n") + @(26)))
                    Assert-FileBytes (Join-Path $evaluationCase 'REC14.DAT') ([byte[]](65,66,65,66,65,66,71,72,32,32,32,32,32,32,71,72,130,255,130,255,130,255,71,72))
                    $processRuns++

                    $recoveryCase = Join-Path $configRoot "$casePrefix-phase15-$profileName"
                    $keyListOutput = if ($hostName -eq 'CLI') { 'F1 NEW' } else { '' }
                    Invoke-Fixture $executable $encodings.Phase15Corrections[$format] $recoveryCase @('--mount', "A=$recoveryCase", '--drive', 'A', '--video', $profileName) "PHASE15 OK`r`n" -ExpectedOutputContains $keyListOutput
                    Assert-FileBytes (Join-Path $recoveryCase 'NUM15.DAT') ([byte[]]([Text.Encoding]::ASCII.GetBytes("-&H10,+&O10,&H10,-16`r`n") + @(26)))
                    Assert-FileBytes (Join-Path $recoveryCase 'REC15.DAT') ([Text.Encoding]::ASCII.GetBytes('ABCD'))
                    $processRuns++

                    $machineCase = Join-Path $configRoot "$casePrefix-phase18-$profileName"
                    Invoke-Fixture $executable $encodings.Phase18Machine[$format] $machineCase @('--mount', "A=$machineCase", '--drive', 'A', '--video', $profileName) "PHASE18 OK`r`n"
                    Assert-FileBytes (Join-Path $machineCase 'CODE.BIN') ([byte[]](0xFD,0,0x50,0x40,1,4,0,0x83,0x07,0x05,0xCB,26))
                    Assert-FileBytes (Join-Path $machineCase 'MACH.DAT') ([byte[]](0,26,255,13,10))
                    $processRuns++
                }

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
                Write-Host "$config $hostName $format passed language, file, device, Phase 10/11/12/13/14/15/18 and eight profile runs."
            }
        }

        $catalog = Invoke-Interpreter -Executable $cli -Arguments @('--list-codepages') -WorkingDirectory $configRoot
        $catalogRows = @(($catalog -split '\r?\n') | Where-Object { $_ -match '^\s*\d+\s+' })
        if ($catalogRows.Count -lt 57 -or !$catalog.Contains('(default)')) {
            throw 'The executable code-page catalog is incomplete.'
        }
        $processRuns++

        $customMapping = Join-Path $configRoot 'CUSTOM.UCP'
        [IO.File]::WriteAllText($customMapping, @'
# Independent Greek sample with undefined high bytes
81:0392
82:0393
99:03B2
AA:03C2
E1:03AC
EA:0386
'@, [Text.Encoding]::ASCII)
        $internationalCases = @(
            @{ Id = '737'; Arguments = @('--codepage', '737'); Text = [byte[]](0x82,0xE1,0xAA); Lower = [byte[]](0xE1,0x99); Upper = [byte[]](0xEA,0x81); NameChars = @(0x0386,0x0392); Profiles = @('ega','cga') },
            @{ Id = '851'; Arguments = @('--codepage', '851'); Text = [byte[]](0xA6,0x9B,0xED); Lower = [byte[]](0x9B,0xD7); Upper = [byte[]](0x86,0xA5); NameChars = @(0x0386,0x0392); Profiles = @('ega','cga') },
            @{ Id = '869'; Arguments = @('--codepage', '869'); Text = [byte[]](0xA6,0x9B,0xED); Lower = [byte[]](0x9B,0xD7); Upper = [byte[]](0x86,0xA5); NameChars = @(0x0386,0x0392); Profiles = @('ega','cga') },
            @{ Id = '1253'; Arguments = @('--codepage', '1253'); Text = [byte[]](0xC3,0xDC,0xF2); Lower = [byte[]](0xDC,0xE2); Upper = [byte[]](0xA2,0xC2); NameChars = @(0x0386,0x0392); Profiles = @('ega') },
            @{ Id = '28597'; Arguments = @('--codepage', '28597'); Text = [byte[]](0xC3,0xDC,0xF2); Lower = [byte[]](0xDC,0xE2); Upper = [byte[]](0xB6,0xC2); NameChars = @(0x0386,0x0392); Profiles = @('ega') },
            @{ Id = '10006'; Arguments = @('--codepage', '10006'); Text = [byte[]](0xA1,0xC0,0xF7); Lower = [byte[]](0xC0,0xE2); Upper = [byte[]](0xCD,0xB5); NameChars = @(0x0386,0x0392); Profiles = @('ega') },
            @{ Id = '850'; Arguments = @('--codepage', '850'); Text = [byte[]](0x82,0x94,0xE1); Lower = [byte[]](0x82,0x94); Upper = [byte[]](0x90,0x99); NameChars = @(0x00C9,0x00D6); Profiles = @('ega') },
            @{ Id = '866'; Arguments = @('--codepage', '866'); Text = [byte[]](0x86,0xEF,0xF1); Lower = [byte[]](0xA6,0xEF); Upper = [byte[]](0x86,0x9F); NameChars = @(0x0416,0x042F); Profiles = @('ega') },
            @{ Id = '874'; Arguments = @('--codepage', '874'); Text = [byte[]](0xA1,0xA2,0xA4); Lower = [byte[]](0xA1,0xA2); Upper = [byte[]](0xA1,0xA2); NameChars = @(0x0E01,0x0E02); Profiles = @('ega') },
            @{ Id = 'custom'; Arguments = @('--codepage-file', $customMapping); Text = [byte[]](0x82,0xE1,0xAA); Lower = [byte[]](0xE1,0x99); Upper = [byte[]](0xEA,0x81); NameChars = @(0x0386,0x0392); Profiles = @('ega') }
        )
        $cpPipe = Join-Path $configRoot 'CPPIPE.BAS'
        [IO.File]::WriteAllText($cpPipe, @'
10 A$=INPUT$(5):IF LEN(A$)<>5 OR ASC(MID$(A$,4,1))<>0 OR ASC(RIGHT$(A$,1))<>255 THEN ERROR 5
20 PRINT A$;:IF EOF(0)<>-1 THEN ERROR 5
30 SYSTEM
'@, [Text.Encoding]::ASCII)
        foreach ($pageCase in $internationalCases) {
            $id = $pageCase.Id
            $source = Join-Path $configRoot "CP-$id.BAS"
            New-CodePageFixture (Join-Path $fixtureRoot 'Phase16CodePages.bas') $source $pageCase.Text $pageCase.Lower $pageCase.Upper
            $programs = Convert-FixtureFormats $cli $source (Join-Path $configRoot "Phase16-$id") $pageCase.Arguments
            $spoolBytes = [byte[]]($pageCase.Text + @(13,10) + [Text.Encoding]::ASCII.GetBytes("PHASE16 OK`r`n"))
            $hostFilename = (-join ($pageCase.NameChars | ForEach-Object { [char]$_ })) + '.DAT'
            foreach ($hostName in @('CLI', 'Desktop')) {
                $executable = if ($hostName -eq 'CLI') { $cli } else { $desktop }
                foreach ($format in @('ASCII', 'FF', 'FE')) {
                    foreach ($profileName in $pageCase.Profiles) {
                        $caseDirectory = Join-Path $configRoot "$hostName-$format-phase16-$id-$profileName"
                        $arguments = $pageCase.Arguments + @('--video', $profileName, '--mount', "A=$caseDirectory", '--drive', 'A')
                        Invoke-Fixture -Executable $executable -Program $programs[$format] -CaseDirectory $caseDirectory -Arguments $arguments -ExpectedSpool '' -ExpectedSpoolBytes $spoolBytes
                        Assert-FileBytes (Join-Path $caseDirectory $hostFilename) ([byte[]]($pageCase.Text + @(13,10,26)))
                        Assert-FileBytes (Join-Path $caseDirectory 'CPREC.DAT') ([byte[]]($pageCase.Text + @(0,255)))
                        $processRuns++
                    }
                }
            }
            $pipeBytes = [byte[]]($pageCase.Text + @(0,255))
            Invoke-Interpreter -Executable $cli -Arguments (@($cpPipe, '--sound', 'off') + $pageCase.Arguments) -WorkingDirectory $configRoot -InputBytes ([byte[]]($pipeBytes + @(26))) -ExpectedOutputBytes $pipeBytes | Out-Null
            $processRuns++
            Write-Host "$config code page $id passed both hosts, all BAS formats, exact filename/data/printer bytes and CLI pipes."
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

        $pipeProgram = Join-Path $redirectCase 'PIPE.BAS'
        [IO.File]::WriteAllText($pipeProgram, @'
10 KEY OFF:CLS:WIDTH 40:PRINT STRING$(50,65);:PRINT TAB(60);"B";
20 IF SCREEN(1,1)<>32 OR POS(0)<>1 OR CSRLIN<>1 THEN ERROR 5
30 OPEN "SCRN:" FOR OUTPUT AS #1:PRINT #1,"X";:CLOSE #1
40 IF SCREEN(1,1)<>88 OR POS(0)<>2 THEN ERROR 5
50 A$=INPUT$(2):IF ASC(A$)<>130 OR ASC(RIGHT$(A$,1))<>255 THEN ERROR 5
60 IF EOF(0)<>-1 OR INKEY$<>"" THEN ERROR 5
70 PRINT A$;:SYSTEM
'@)
        $expected = [byte[]]([Text.Encoding]::ASCII.GetBytes(('A' * 50) + (' ' * 9) + 'B') + @(130,255))
        Invoke-Interpreter $cli @($pipeProgram, '--sound', 'off') $redirectCase -InputBytes ([byte[]](130,255,26)) -ExpectedOutputBytes $expected | Out-Null
        $processRuns++

        $endProgram = Join-Path $redirectCase 'END.BAS'
        [IO.File]::WriteAllText($endProgram, @'
10 ON ERROR GOTO 100
20 OPEN "END.DAT" FOR OUTPUT AS #1:PRINT #1,"PENDING";
30 PRINT "BEFORE";:A$=INPUT$(1)
40 PRINT "AFTER":SYSTEM
100 PRINT "TRAPPED";ERR:RESUME NEXT
'@)
        foreach ($dosTerminator in @($true, $false)) {
            $inputData = if ($dosTerminator) { [byte[]](26) } else { [byte[]]@() }
            Invoke-Interpreter $cli @($endProgram, '--sound', 'off') $redirectCase -InputBytes $inputData -ExpectedExitCode 1 -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes('BEFORE')) | Out-Null
            Assert-FileBytes (Join-Path $redirectCase 'END.DAT') ([byte[]]([Text.Encoding]::ASCII.GetBytes('PENDING') + @(26)))
            $processRuns++
        }
        $commands = @'
10 ON ERROR GOTO 100
20 PRINT "BEFORE";:A$=INPUT$(1)
30 PRINT "AFTER":SYSTEM
100 PRINT "TRAPPED";ERR:RESUME NEXT
RUN
'@
        $commands += "`r`n" + [char]26
        Invoke-Interpreter $cli @('--sound', 'off') $redirectCase -InputText $commands -ExpectedExitCode 1 -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes("$startupBanner`r`nOk`r`nBEFORE")) | Out-Null
        $processRuns++
        Invoke-Interpreter $cli @('--sound', 'off') $redirectCase -InputText "PRINT 1`r`n" -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes("$startupBanner`r`nOk`r`n 1 `r`nOk`r`n")) | Out-Null
        $processRuns++
        $inputCommands = @'
LINE INPUT "N";A%
PRINT "STILL"
DIM A$(0)
LINE INPUT "ARR";A$(1)
PRINT "ALSO STILL"
LINE INPUT C$ 123
THIS IS INPUT
WRITE C$
SYSTEM
'@
        $inputExpected = "$startupBanner`r`nOk`r`nN`r`nType mismatch`r`nOk`r`nSTILL`r`nOk`r`nOk`r`nARR`r`nSubscript out of range`r`nOk`r`nALSO STILL`r`nOk`r`n`r`nSyntax error`r`nOk`r`n`"THIS IS INPUT`"`r`nOk`r`n"
        Invoke-Interpreter $cli @('--sound', 'off') $redirectCase -InputText ($inputCommands + "`r`n") -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes($inputExpected)) | Out-Null
        $processRuns++
        $radixCommands = @'
10 INPUT A%,B%
20 WRITE A%,B%
30 SYSTEM
RUN
2,-&H10
3,+&O10
&H10,&O10
'@
        $radixExpected = "$startupBanner`r`nOk`r`n? `r`n?Redo from start`r`n? `r`n?Redo from start`r`n? `r`n16,8`r`n"
        Invoke-Interpreter $cli @('--sound', 'off') $redirectCase -InputText ($radixCommands + "`r`n") -ExpectedOutputBytes ([Text.Encoding]::ASCII.GetBytes($radixExpected)) | Out-Null
        $processRuns++
        Write-Host "$config CP437 pipes, independent screen state and forced EOF exit passed."
    }
    $completed = $true
    Write-Host "`nAcceptance passed: $processRuns actual interpreter process runs, in addition to the test suites and fixture encoding."
} finally {
    if ($completed) {
        $resolvedRunRoot = (Resolve-Path -LiteralPath $runRoot).Path
        $repoPrefix = $repoRoot.TrimEnd('\') + '\'
        if (!$resolvedRunRoot.StartsWith($repoPrefix, [StringComparison]::OrdinalIgnoreCase) -or
            [IO.Path]::GetFileName($resolvedRunRoot) -notlike '.compatibility-verify-*') {
            throw "Refusing to remove a directory outside the verification workspace: $resolvedRunRoot"
        }
        Remove-Item -LiteralPath $resolvedRunRoot -Recurse -Force
    } else {
        Write-Host "Verification artifacts retained in $runRoot."
    }
}
