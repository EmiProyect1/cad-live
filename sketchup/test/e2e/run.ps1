# Prueba de punta a punta: un servidor en el puerto 8555 y dos SketchUp 2026 reales (A y B).
# Uso: powershell -ExecutionPolicy Bypass -File sketchup\test\e2e\run.ps1
param(
  [string]$SketchUp = 'C:\Program Files\SketchUp\SketchUp 2026\SketchUp\SketchUp.exe',
  [int]$TimeoutSeconds = 240
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$out = Join-Path $here 'out'
$serverDir = Resolve-Path (Join-Path $here '..\..\..\server')

if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory $out | Out-Null

$env:PORT = '8555'
$env:LOCK_GRACE_MS = '5000'
$env:CADLIVE_E2E_URL = 'ws://localhost:8555'
$server = Start-Process node -ArgumentList 'src/main.js' -WorkingDirectory $serverDir -PassThru -WindowStyle Hidden `
  -RedirectStandardOutput (Join-Path $out 'server.log') -RedirectStandardError (Join-Path $out 'server.err')
Start-Sleep -Seconds 1

# Abrir un .skp evita la pantalla de bienvenida, que bloquea el script de arranque.
# Se usa una copia de la plantilla vacía que trae SketchUp; nunca se guarda.
$template = Join-Path (Split-Path $SketchUp) 'resources\en-US\Templates\Temp01b - Simple.skp'
$procs = foreach ($role in 'a', 'b') {
  $skp = Join-Path $out "$role.skp"
  Copy-Item $template $skp
  Start-Process $SketchUp -PassThru -ArgumentList '-RubyStartup', "`"$(Join-Path $here "e2e_$role.rb")`"", "`"$skp`""
}
$a, $b = $procs

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline -and -not ((Test-Path "$out\a_fin") -and (Test-Path "$out\b_fin"))) {
  Start-Sleep -Seconds 1
}

foreach ($p in @($a, $b, $server)) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }

foreach ($role in 'a', 'b') {
  Write-Host "===== $role ====="
  if (Test-Path "$out\$role.log") { Get-Content "$out\$role.log" -Encoding UTF8 } else { Write-Host '(sin log: el script no llegó a correr)' }
}
$logs = Get-Content "$out\*.log" -Encoding UTF8 -ErrorAction SilentlyContinue
$fails = @($logs | Select-String -Pattern 'FAIL|ERROR').Count
$passes = @($logs | Select-String -Pattern 'PASS').Count
Write-Host "Resultado: $passes PASS, $fails FAIL/ERROR"
if ($fails -gt 0 -or $passes -eq 0) { exit 1 }
