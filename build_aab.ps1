# Script para compilar el App Bundle (AAB) firmado de Guitar Hands (dev.fierro.guitarhands).
param (
    [string]$VersionName = "",
    [int]$VersionCode    = 0
)

$ErrorActionPreference = "Stop"
$KeyProps = "android\key.properties"
$AabPath  = "build\app\outputs\bundle\release\app-release.aab"

# Flutter necesita PowerShell.exe en el PATH para compilar en Windows
$psDir = "C:\Windows\System32\WindowsPowerShell\v1.0"
if ($env:PATH -notlike "*$psDir*") {
    $env:PATH = "$psDir;$env:PATH"
}

function Resolve-Flutter {
    # Preferir el SDK que usa el proyecto (android\local.properties), hay varios instalados
    $localProps = Join-Path $PSScriptRoot "android\local.properties"
    if (Test-Path $localProps) {
        $sdkLine = (Get-Content $localProps) | Where-Object { $_ -match "^flutter\.sdk=" }
        if ($sdkLine) {
            $sdk = ($sdkLine -replace "^flutter\.sdk=", "") -replace "\\\\", "\"
            $bat = Join-Path $sdk "bin\flutter.bat"
            if (Test-Path $bat) { return $bat }
        }
    }
    foreach ($c in @(
        "C:\dev\flutter\bin\flutter.bat",
        (Join-Path $env:USERPROFILE "flutter\bin\flutter.bat"),
        "C:\flutter\bin\flutter.bat",
        "C:\src\flutter\bin\flutter.bat"
    )) {
        if (Test-Path $c) { return $c }
    }
    if (Get-Command flutter -ErrorAction SilentlyContinue) { return "flutter" }
    Write-Error "flutter no se encontró ni en PATH ni en ubicaciones típicas."
}
$Flutter = Resolve-Flutter

Set-Location $PSScriptRoot

if (-not (Test-Path $KeyProps)) {
    Write-Error "No se encontro android\key.properties. El AAB no se puede firmar."
}

# Bump de version opcional
$LocalProps = "android\local.properties"
if (($VersionName -ne "") -or ($VersionCode -gt 0)) {
    if (Test-Path $LocalProps) {
        $lp = Get-Content $LocalProps -Raw
        if ($VersionName -ne "") {
            $lp = $lp -replace "flutter\.versionName=.*", "flutter.versionName=$VersionName"
            Write-Host "--- versionName -> $VersionName ---" -ForegroundColor Cyan
        }
        if ($VersionCode -gt 0) {
            $lp = $lp -replace "flutter\.versionCode=.*", "flutter.versionCode=$VersionCode"
            Write-Host "--- versionCode -> $VersionCode ---" -ForegroundColor Cyan
        }
        Set-Content $LocalProps $lp
    }
}

# Limpiar el AAB anterior para no confundir un build fallido con uno viejo
if (Test-Path $AabPath) {
    Remove-Item $AabPath -Force
    Write-Host "AAB anterior eliminado." -ForegroundColor DarkGray
}

Write-Host "--- Iniciando compilacion de Flutter (App Bundle Release firmado) ---" -ForegroundColor Cyan

& $Flutter build appbundle --release

if (($LASTEXITCODE -eq 0) -and (Test-Path $AabPath)) {
    Write-Host "`nEXITO: App Bundle firmado generado en:" -ForegroundColor Green
    Write-Host (Resolve-Path $AabPath).Path -ForegroundColor Yellow
} else {
    Write-Host "`nError durante la compilacion." -ForegroundColor Red
    exit 1
}
