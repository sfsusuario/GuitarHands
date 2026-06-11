# Guitar Hands — levantar en celular Android conectado por USB
# Uso: .\run_on_phone.ps1          (modo debug normal)
#      .\run_on_phone.ps1 -Release  (modo release, más rápido)
#      .\run_on_phone.ps1 -Profile  (modo profile, para profiling)

param(
    [switch]$Release,
    [switch]$Profile,
    [string]$Device = "w4w8vwq8eqd6bqsc"
)

Set-Location $PSScriptRoot

$flutter = "C:\dev\flutter\bin\flutter.bat"

# ──────────────────────────────────────────
# 1. Verificar que Flutter existe
# ──────────────────────────────────────────
if (-not (Test-Path $flutter)) {
    Write-Error "No se encontró Flutter en $flutter. Ajusta la ruta en este script."
    exit 1
}

# ──────────────────────────────────────────
# 2. Verificar que el dispositivo está conectado
# ──────────────────────────────────────────
Write-Host ""
Write-Host "=== Buscando dispositivo $Device ===" -ForegroundColor Cyan

$deviceLines = & $flutter devices --machine 2>$null | ConvertFrom-Json 2>$null
$targetDevice = $null
if ($deviceLines) {
    $targetDevice = $deviceLines | Where-Object { $_.id -eq $Device }
}

if (-not $targetDevice) {
    Write-Host ""
    Write-Host "Dispositivo '$Device' no encontrado." -ForegroundColor Yellow
    Write-Host "Dispositivos disponibles ahora:" -ForegroundColor White
    & $flutter devices
    Write-Host ""
    Write-Host "Pasos para conectar tu celular:" -ForegroundColor White
    Write-Host "  1. En el celular: Ajustes → Acerca del teléfono → toca 7 veces 'Número de compilación'"
    Write-Host "  2. Ajustes → Opciones de desarrollador → Depuración USB: ON"
    Write-Host "  3. Conecta el cable USB y acepta la alerta de 'Permitir depuración'"
    Write-Host "  4. Vuelve a ejecutar este script"
    exit 1
}

Write-Host "Dispositivo encontrado: $($targetDevice.name)" -ForegroundColor Green
Write-Host ""

# ──────────────────────────────────────────
# 3. flutter pub get (si hace falta)
# ──────────────────────────────────────────
Write-Host "=== Actualizando dependencias ===" -ForegroundColor Cyan
& $flutter pub get
if ($LASTEXITCODE -ne 0) { Write-Error "flutter pub get falló"; exit 1 }

# ──────────────────────────────────────────
# 4. Elegir modo de compilación
# ──────────────────────────────────────────
$modeFlag = "--debug"
$modeLabel = "debug"
if ($Release) { $modeFlag = "--release"; $modeLabel = "release" }
if ($Profile) { $modeFlag = "--profile"; $modeLabel = "profile" }

Write-Host ""
Write-Host "=== Compilando y lanzando en modo $modeLabel ===" -ForegroundColor Cyan
Write-Host "(La primera compilación puede tardar 2-4 minutos)" -ForegroundColor DarkGray
Write-Host ""

# ──────────────────────────────────────────
# 5. flutter run
# ──────────────────────────────────────────
& $flutter run $modeFlag -d $Device

if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "La app falló al lanzarse. Prueba estos pasos:" -ForegroundColor Red
    Write-Host "  • flutter clean && flutter pub get" -ForegroundColor Yellow
    Write-Host "  • Comprueba que el celular aceptó la alerta de depuración USB" -ForegroundColor Yellow
    Write-Host "  • Verifica que el cable transfiere datos (no solo carga)" -ForegroundColor Yellow
    exit 1
}
