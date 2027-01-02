# Builds RE4Coop-4P-v18.exe (Multiplayer Mod - Resident Evil 4, up to 4 players) from this folder.
# Needs only Windows with .NET Framework 4.x (csc.exe ships with Windows) and REFramework's dinput8.dll
# in third_party\REFramework\ at the root of the repository (see the main README.md).
#
# Usage (PowerShell, in this folder):
#   powershell -ExecutionPolicy Bypass -File .\build.ps1
param([string]$Out = "dist\RE4Coop-4P-v18.exe")

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location $root

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw "csc.exe not found. Install or enable .NET Framework 4.x." }

$dll = Join-Path $root '..\..\third_party\REFramework\dinput8.dll'
if (-not (Test-Path $dll)) { throw "Missing $dll. Download REFramework for RE4 and copy its dinput8.dll there (see the main README.md)." }

# Lua scripts embedded in the exe. The exe writes them to <game>\reframework\autorun when it starts.
$scripts = @(
  'coop_0_medidor.lua', 'coop_0_semente.lua', 'coop_0_pecas.lua', 'coop_mundo.lua', 'coop_verdugo.lua', 'posicao.lua', 'coop_clone_multi.lua', 'coop_corpo.lua', 'coop_inimigos.lua', 'coop_gore.lua', 'coop_fases.lua', 'coop_spawns.lua', 'coop_flags.lua',
  'coop_menu.lua', 'coop_itens.lua', 'coop_portas.lua', 'coop_som.lua', 'coop_granadas.lua',
  'coop_placa.lua', 'coop_puxar.lua', 'coop_armadilhas.lua', 'coop_animais.lua', 'coop_troca.lua',
  'coop_voo.lua', 'coop_limbo.lua', 'coop_cutscene.lua', 'coop_idiomas.lua', 'coop_idiomas_zh.lua', 'coop_chat.lua',
  'coop_aleatorio.lua', 'coop_armas.lua', 'coop_itens_aleatorios.lua', 'coop_partilha.lua', 'coop_fogo_amigo.lua', 'coop_dellago.lua', 'coop_lutas.lua', 'coop_juntos.lua', 'coop_dificuldade.lua', 'coop_reviver.lua',
  'coop_mundo2.lua', 'coop_online.lua', 'coop_movimentos.lua', 'coop_pescoco.lua', 'coop_largar.lua', 'coop_mala.lua', 'coop_mapa_dados.lua', 'coop_mapa.lua', 'coop_parte_ashley.lua', 'coop_lanterna.lua', 'coop_ashley.lua', 'coop_missoes.lua', 'coop_historia.lua', 'coop_saida.lua'
)

$outPath = Join-Path $root $Out
New-Item -ItemType Directory -Force (Split-Path $outPath) | Out-Null

$a = @('/nologo', '/optimize+', "/out:$outPath", '/r:System.Windows.Forms.dll', '/r:System.Management.dll', "/win32manifest:$(Join-Path $root 'src\app.manifest')",
       (Join-Path $root 'src\RE4Coop.cs'), (Join-Path $root 'src\Rede.cs'), (Join-Path $root 'src\Canal.cs'), (Join-Path $root 'src\Diagnostico.cs'), (Join-Path $root 'src\Steam.cs'), (Join-Path $root 'src\Limpeza.cs'))
$a += "/resource:$dll,dinput8.dll"
foreach ($s in $scripts) {
  $p = Join-Path $root "scripts\$s"                                      # the scripts that differ from the .dll version
  if (-not (Test-Path $p)) { $p = Join-Path $root "..\scripts\$s" }      # all the others are the same
  if (-not (Test-Path $p)) { throw "Missing script: $p" }
  $a += "/resource:$p,$s"
}

& $csc @a
if ($LASTEXITCODE -ne 0) { throw "csc failed with exit code $LASTEXITCODE" }
Write-Host "Built: $outPath"
