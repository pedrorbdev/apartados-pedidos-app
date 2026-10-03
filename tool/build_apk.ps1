param(
    [string]$TargetPlatform = 'android-arm64',
    [int]$MaxSizeMB = 22
)

$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
if ($repo -match '[^\x00-\x7F]') {
    throw ("La ruta del proyecto contiene caracteres no ASCII: {0}. El paso AOT (gen_snapshot) no puede leer rutas con acentos y el build falla con 'Unable to read file: ...app.dill'. Movi el proyecto a una ruta tipo C:\src\apartados-pedidos-app." -f $repo)
}

Set-Location $repo

flutter build apk --release --target-platform $TargetPlatform --analyze-size
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apk = Get-Item 'build\app\outputs\flutter-apk\app-release.apk'
$mb = [math]::Round($apk.Length / 1MB, 2)

Write-Host ''
Write-Host ("APK: {0} MB (max {1} MB)" -f $mb, $MaxSizeMB)

if ($mb -gt $MaxSizeMB) {
    throw ("APK de {0} MB supera el maximo de {1} MB. Falta --target-platform={2} o se agrego otra ABI." -f $mb, $MaxSizeMB, $TargetPlatform)
}

Write-Host ("Listo: {0}" -f $apk.FullName)
