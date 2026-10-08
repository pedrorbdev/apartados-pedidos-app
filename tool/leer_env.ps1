# Lector de credenciales de Supabase. Se carga con dot-source, no con
# `&`, justamente para que las funciones queden disponibles:
#
#   . "$PSScriptRoot\leer_env.ps1"
#
# Lo usan tool\run.ps1 y tool\build_apk.ps1, que es la idea: las dos rutas que
# arrancan la app tienen que exigir las mismas dos variables, y si divergen
# vuelve el bug de compilar sin credenciales y que la app caiga a otra fuente sin
# avisar.
#
# Lee `clave=valor` por línea. Se saltean los comentarios (`#`), las líneas
# vacías y lo que venga sin `=`. El valor puede ir entre comillas.

function ImportarCredencialesSupabase {
    <#
    .SYNOPSIS
    Devuelve @{ Url; PublishableKey } con lo que hay en el archivo .env.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [string]$Ruta
    )

    if (-not (Test-Path -LiteralPath $Ruta)) {
        throw ("No existe {0}. Crealo en la raiz del repo con las dos lineas:" -f $Ruta) + "`n" +
              "  SUPABASE_URL=https://<ref>.supabase.co" + "`n" +
              "  SUPABASE_PUBLISHABLE_KEY=sb_publishable_..."
    }

    $valores = @{}
    foreach ($linea in Get-Content -LiteralPath $Ruta) {
        $linea = $linea.Trim()
        if (-not $linea -or $linea.StartsWith('#')) { continue }
        $i = $linea.IndexOf('=')
        if ($i -lt 1) { continue }
        $clave = $linea.Substring(0, $i).Trim()
        $valor = $linea.Substring($i + 1).Trim().Trim('"').Trim("'")
        $valores[$clave] = $valor
    }

    $faltantes = @()
    foreach ($clave in @('SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY')) {
        if (-not $valores[$clave]) { $faltantes += $clave }
    }
    if ($faltantes.Count -gt 0) {
        throw ("{0} no esta definido en {1}." -f ($faltantes -join ' y '), $Ruta) +
              " Se necesitan las dos: sin ellas main() tira antes de levantar la ventana, porque una app sin backend no se puede distinguir de una que no esta escribiendo en la base."
    }

    @{
        Url            = $valores['SUPABASE_URL']
        PublishableKey = $valores['SUPABASE_PUBLISHABLE_KEY']
    }
}

function Get-SupabaseDefines {
    <#
    .SYNOPSIS
    Arma los dos --dart-define que lee lib\data\supabase_client.dart.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Credenciales
    )

    @(
        "--dart-define=SUPABASE_URL=$($Credenciales.Url)"
        "--dart-define=SUPABASE_PUBLISHABLE_KEY=$($Credenciales.PublishableKey)"
    )
}