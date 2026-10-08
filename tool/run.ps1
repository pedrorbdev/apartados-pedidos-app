<#
    Levanta la app contra Supabase. Es la forma soportada de correrla: lee las
    credenciales de `.env`, arma los dos --dart-define y se los pasa a `flutter
    run`.

        powershell -ExecutionPolicy Bypass -File tool\run.ps1

    Los defines son constantes de compilacion: no hay forma de ponerlas despues
    de arrancar. Sin ellas `main()` tira, asi que `flutter run` a secas no
    levanta nada.

    `-d`/`-DeviceId` elige el dispositivo (sin esto usa el unico que haya) y lo
    que sobre va a `flutter run` sin tocar:

        powershell -ExecutionPolicy Bypass -File tool\run.ps1 -d emulator-5554
#>
param(
    [Alias('d')]
    [string]$DeviceId,

    # Lo que sobra se pasa a `flutter run` tal cual.
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Resto
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\leer_env.ps1"

$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

$credenciales = ImportarCredencialesSupabase -Ruta (Join-Path $repo '.env')
$defines = Get-SupabaseDefines -Credenciales $credenciales

$extra = @()
if ($DeviceId) { $extra += @('--device-id', $DeviceId) }

$argumentos = @('run') + $defines + $extra + $Resto
Write-Host ("flutter {0}" -f ($argumentos -join ' '))
Write-Host ''

flutter @argumentos
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }