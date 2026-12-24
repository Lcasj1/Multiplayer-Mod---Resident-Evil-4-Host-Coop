# Builds RE4Coop-Uninstall.exe from this folder. Needs only Windows with .NET Framework 4.x.
#
# Usage (PowerShell, in this folder):
#   powershell -ExecutionPolicy Bypass -File .\build.ps1
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw "csc.exe not found. Install or enable .NET Framework 4.x." }
New-Item -ItemType Directory -Force "$root\dist" | Out-Null
& $csc /nologo /optimize+ /codepage:65001 "/out:$root\dist\RE4Coop-Uninstall.exe" "/win32manifest:$root\app.manifest" "$root\Desinstalar.cs"
if ($LASTEXITCODE -ne 0) { throw "csc failed with exit code $LASTEXITCODE" }
Write-Host "Built: $root\dist\RE4Coop-Uninstall.exe"
