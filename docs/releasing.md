# Releasing XsBasic

## Prepare the release

Use a Windows x64 development machine with X# 3.1, the .NET 10 SDK and the .NET 10 Desktop Runtime. NuGet supplies the test dependencies and the runtime packs for self-contained publishing. The application projects use the X# implementation and .NET framework without third-party NuGet package dependencies.

Set the release version once in [Directory.Build.props](../Directory.Build.props). Both hosts derive their version display from the assembly metadata. Update the [changelog](../CHANGELOG.md), README download examples and compatibility verification results for the release. Preserve the MIT license and all third-party notices.

## Verify the release

Run the full integrated acceptance suite from the repository root.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Verify-Compatibility.ps1 -Configuration Both
```

It builds the actual X# projects, runs the Core and desktop xUnit tests, and tests both executables with ASCII, tokenized and protected fixtures. Use `-NoRestore` when the solution's NuGet dependencies have already been restored.

Run the pinned full CPU corpora in both configurations after the integrated build. Use `-Download` on the first run to obtain the missing hardware datasets, which are kept under the ignored `legacy/cpu-tests` directory.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Verify-Cpu.ps1 -Configuration Debug -Full -Download -NoBuild
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Verify-Cpu.ps1 -Configuration Release -Full -NoBuild
```

Review the changes, update the verification evidence in the [compatibility roadmap](roadmap.md) and commit the release changes. Build the downloadable packages from that release commit so their assembly metadata identifies the corresponding source revision.

## Build portable ZIP packages

Run the [release packaging script](../scripts/Publish-Release.ps1) from the repository root. This command builds both Windows x64 deployment modes and pins the self-contained runtime to the .NET patch used for 1.0.0.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Publish-Release.ps1 -RuntimeVersion 10.0.14
```

Use `-Mode SelfContained` or `-Mode FrameworkDependent` to build one package. Omit `-RuntimeVersion` to use the self-contained runtime patch selected by the installed SDK. The script publishes both hosts separately, retains the required runtime files and notices, verifies the version and absence of obsolete editor components, and writes the archives and SHA-256 manifest to a new build folder under `artifacts/release/<version>/`. The completed folder is printed at the end of the run.

| File for 1.0.0 | Contents |
|---|---|
| `XsBasic-1.0.0-win-x64-self-contained.zip` | Desktop and CLI with the .NET runtime bundled |
| `XsBasic-1.0.0-win-x64-framework-dependent.zip` | Desktop and CLI requiring the .NET 10 Desktop Runtime (x64) |
| `SHA256SUMS.txt` | SHA-256 checksum for each ZIP produced by the packaging run |

Extract each completed ZIP into a fresh folder and run the following commands from that folder.

```powershell
.\CLI\XsBasic.Cli.exe --version
.\CLI\XsBasic.Cli.exe --list-codepages
.\Desktop\XsBasic.Desktop.exe .\examples\SHOWCASE.BAS
```

Check that the version matches the release, the EGA showcase displays its graphics, and the desktop returns to BASIC after a key press. Open **Edit Source...**, edit and run a short program, and test a BASIC file using a selected Greek code page. For the self-contained build, also verify that the package runs on a compatible Windows x64 machine without a separately installed .NET runtime when such a machine is available. Verify the archive checksums with `Get-FileHash -Algorithm SHA256` and confirm that the required license files and supplemental code-page tables are included.

## Create and publish the release

After the release commit and package verification, create the annotated version tag. For 1.0.0, use the following commands.

```powershell
git status --short
git tag -a v1.0.0 -m "XsBasic 1.0.0"
```

If the repository has no remote yet, create an empty GitHub repository and add its URL as `origin`. Replace the example URL with the actual repository URL.

```powershell
git remote -v
git remote add origin https://github.com/YOUR-ACCOUNT/XsBasic.git
git push -u origin HEAD
git push origin v1.0.0
```

On GitHub, create a release for the existing `v1.0.0` tag, title it **XsBasic 1.0.0**, use the corresponding changelog entry as the release notes, and upload the two ZIP files and `SHA256SUMS.txt` from the same completed packaging run. Review the draft, then publish it as a stable release. GitHub provides source archives for the tag automatically.

With an authenticated GitHub CLI, the same release can be created from the repository root. Replace the build folder below with the path printed by the packaging script.

```powershell
$releaseFolder = '.\artifacts\release\1.0.0\YOUR-BUILD-FOLDER'
gh release create v1.0.0 --verify-tag --title "XsBasic 1.0.0" --notes-file CHANGELOG.md `
  (Join-Path $releaseFolder 'XsBasic-1.0.0-win-x64-self-contained.zip') `
  (Join-Path $releaseFolder 'XsBasic-1.0.0-win-x64-framework-dependent.zip') `
  (Join-Path $releaseFolder 'SHA256SUMS.txt')
```

See the [GitHub release documentation](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) and [.NET publishing documentation](https://learn.microsoft.com/en-us/dotnet/core/deploying/) for additional details.
