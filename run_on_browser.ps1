# Ejecuta Guitar Hands en el navegador (Flutter web).
#
# Uso:
#   .\run_on_browser.ps1                # modo debug en Chrome (hot reload)
#   .\run_on_browser.ps1 -Release      # build optimizado
#   .\run_on_browser.ps1 -Port 9000    # puerto fijo del servidor web
#   .\run_on_browser.ps1 -Device edge  # otro navegador (chrome | edge | web-server)
#
# Nota: la app esta pensada para movil/escritorio. En web los gestos
# faciales y los tonos se desactivan solos (los plugins no tienen soporte
# web), pero el reproductor, la mano 3D y la biblioteca funcionan.

[CmdletBinding()]
param(
    [switch]$Release,
    [int]$Port = 8080,
    [ValidateSet('chrome', 'edge', 'web-server')]
    [string]$Device = 'chrome'
)

$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
Set-Location $projectRoot

# --- Localizar Flutter (PATH o instalacion tipica del usuario) -------------
$flutter = $null
$cmd = Get-Command flutter -ErrorAction SilentlyContinue
if ($null -ne $cmd) {
    $flutter = $cmd.Source
} else {
    $candidates = @(
        (Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'),
        'C:\flutter\bin\flutter.bat',
        'C:\src\flutter\bin\flutter.bat'
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $flutter = $c; break }
    }
}
if ($null -eq $flutter) {
    Write-Error 'No se encontro Flutter. Instalalo o agregalo al PATH.'
}
Write-Host "Usando Flutter: $flutter" -ForegroundColor Cyan

# --- Habilitar soporte web si hace falta -----------------------------------
& $flutter config --enable-web | Out-Null

if (-not (Test-Path (Join-Path $projectRoot 'web'))) {
    Write-Host 'Carpeta web/ no existe; habilitando la plataforma web...' -ForegroundColor Yellow
    & $flutter create . --platforms=web
    if ($LASTEXITCODE -ne 0) {
        Write-Error 'No se pudo habilitar la plataforma web en el proyecto.'
    }
}

# --- Dependencias -----------------------------------------------------------
& $flutter pub get
if ($LASTEXITCODE -ne 0) {
    Write-Error 'flutter pub get fallo. Revisa la version del SDK (el proyecto requiere Flutter >= 3.44).'
}

# --- Ejecutar ----------------------------------------------------------------
$runArgs = @('run', '-d', $Device, '--web-port', "$Port")
if ($Release) { $runArgs += '--release' }

Write-Host "Lanzando Guitar Hands en '$Device' (puerto $Port)..." -ForegroundColor Green
if ($Device -eq 'web-server') {
    Write-Host "Abre http://localhost:$Port cuando el servidor arranque." -ForegroundColor Green
}
& $flutter @runArgs
exit $LASTEXITCODE
