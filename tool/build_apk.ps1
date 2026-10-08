param(
    [string]$TargetPlatform = 'android-arm64',
    [int]$MaxSizeMB = 22,
    # SPEC 18. Si se dejan vacias se leen de .env con leer_env.ps1. Si se pasan
    # por parametro tienen que venir las dos. No hay modo sin credenciales:
    # se compilan dentro del APK, asi que no se pueden cambiar despues, y una
    # app sin backend no se puede distinguir de una que no esta guardando nada.
    [string]$SupabaseUrl = $env:SUPABASE_URL,
    [string]$SupabasePublishableKey = $env:SUPABASE_PUBLISHABLE_KEY
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\leer_env.ps1"

$repo = Split-Path -Parent $PSScriptRoot
if ($repo -match '[^\x00-\x7F]') {
    throw ("La ruta del proyecto contiene caracteres no ASCII: {0}. El paso AOT (gen_snapshot) no puede leer rutas con acentos y el build falla con 'Unable to read file: ...app.dill'. Movi el proyecto a una ruta tipo C:\src\apartados-pedidos-app." -f $repo)
}

Set-Location $repo

if ($SupabaseUrl -or $SupabasePublishableKey) {
    $faltantes = @()
    if (-not $SupabaseUrl) { $faltantes += 'SUPABASE_URL' }
    if (-not $SupabasePublishableKey) { $faltantes += 'SUPABASE_PUBLISHABLE_KEY' }
    if ($faltantes.Count -gt 0) {
        throw ("Falta {0} por parametro o por el entorno. Van las dos o ninguna." -f ($faltantes -join ' y '))
    }
    $credenciales = @{ Url = $SupabaseUrl; PublishableKey = $SupabasePublishableKey }
} else {
    $credenciales = ImportarCredencialesSupabase -Ruta (Join-Path $repo '.env')
}

$defines = Get-SupabaseDefines -Credenciales $credenciales

flutter build apk --release --target-platform $TargetPlatform --analyze-size @defines
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apk = Get-Item 'build\app\outputs\flutter-apk\app-release.apk'
$mb = [math]::Round($apk.Length / 1MB, 2)

Write-Host ''
Write-Host ("APK: {0} MB (max {1} MB)" -f $mb, $MaxSizeMB)

if ($mb -gt $MaxSizeMB) {
    throw ("APK de {0} MB supera el maximo de {1} MB. Falta --target-platform={2} o se agrego otra ABI." -f $mb, $MaxSizeMB, $TargetPlatform)
}

Write-Host ("Listo: {0}" -f $apk.FullName)
