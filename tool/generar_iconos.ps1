# Genera los iconos de Android e iOS desde branding/app_icon.png.
# Uso:  powershell -ExecutionPolicy Bypass -File tool\generar_iconos.ps1
#      -RutaRaiz escribe sobre otra copia del proyecto.

param(
    [string]$RutaRaiz = (Split-Path -Parent $PSScriptRoot),
    [string]$Maestro = 'branding\app_icon.png'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$archivoMaestro = Join-Path $RutaRaiz $Maestro
if (-not (Test-Path $archivoMaestro)) {
    throw "No existe el logo maestro: $archivoMaestro"
}

$script:origen = [System.Drawing.Bitmap]::new((Resolve-Path $archivoMaestro).Path)
if ($script:origen.Width -ne $script:origen.Height) {
    throw "El logo maestro debe ser cuadrado; mide $($script:origen.Width)x$($script:origen.Height)"
}

$sumaR = 0; $sumaG = 0; $sumaB = 0
foreach ($x in 0, ($script:origen.Width - 1)) {
    foreach ($y in 0, ($script:origen.Height - 1)) {
        $c = $script:origen.GetPixel($x, $y)
        $sumaR += $c.R; $sumaG += $c.G; $sumaB += $c.B
    }
}
$script:fondo = [System.Drawing.Color]::FromArgb(
    255,
    [int][Math]::Round($sumaR / 4),
    [int][Math]::Round($sumaG / 4),
    [int][Math]::Round($sumaB / 4)
)
$hexFondo = '#{0:X2}{1:X2}{2:X2}' -f $script:fondo.R, $script:fondo.G, $script:fondo.B

function Get-Bitmap {
    param([int]$Lado, [double]$Fraccion = 1.0)
    $bitmap = [System.Drawing.Bitmap]::new($Lado, $Lado, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.Clear($script:fondo)
    $dibujado = [int][Math]::Round($Lado * $Fraccion)
    $margen = [int][Math]::Round(($Lado - $dibujado) / 2)
    $g.DrawImage($script:origen, $margen, $margen, $dibujado, $dibujado)
    $g.Dispose()
    return $bitmap
}

function New-Carpeta {
    param([string]$Ruta)
    $carpeta = Split-Path -Parent $Ruta
    if (-not (Test-Path $carpeta)) {
        New-Item -ItemType Directory -Path $carpeta -Force | Out-Null
    }
}

function Save-Png {
    param([System.Drawing.Bitmap]$Bitmap, [string]$Ruta)
    New-Carpeta $Ruta
    $Bitmap.Save($Ruta, [System.Drawing.Imaging.ImageFormat]::Png)
    $Bitmap.Dispose()
}

function Get-Forma {
    param([string]$Tipo, [double]$Lado)
    $forma = [System.Drawing.Drawing2D.GraphicsPath]::new()
    if ($Tipo -eq 'circulo') {
        $forma.AddEllipse(0.0, 0.0, $Lado, $Lado)
    } else {
        $radio = $Lado * 0.2237
        $forma.AddArc(0.0, 0.0, $radio * 2, $radio * 2, 180, 90)
        $forma.AddArc($Lado - $radio * 2, 0.0, $radio * 2, $radio * 2, 270, 90)
        $forma.AddArc($Lado - $radio * 2, $Lado - $radio * 2, $radio * 2, $radio * 2, 0, 90)
        $forma.AddArc(0.0, $Lado - $radio * 2, $radio * 2, $radio * 2, 90, 90)
        $forma.CloseFigure()
    }
    return $forma
}

function Get-Previsualizacion {
    $grupos = @(
        @{ Titulo = 'Android launcher, icono plano'; Forma = ''; Lados = @(48, 72, 96, 144, 192) },
        @{ Titulo = 'Android 8+, icono adaptativo'; Forma = 'circulo'; Lados = @(48, 72, 96, 144, 192) },
        @{ Titulo = 'iOS, con la mascara del sistema'; Forma = 'squircle'; Lados = @(40, 60, 120, 180, 1024) }
    )

    $zoomMaximo = 1.35
    $zoomMaximo1024 = 0.26
    $relleno = 14.0
    $altoTitulo = 30.0
    $ancho = 0.0
    foreach ($grupo in $grupos) {
        $suma = ($grupo.Lados | Measure-Object -Sum).Sum
        $ancho = [Math]::Max($ancho, $suma * $zoomMaximo + ($grupo.Lados.Count + 1) * $relleno)
    }
    $ancho = [Math]::Ceiling($ancho)
    $alto = [Math]::Ceiling($grupos.Count * (280 + $altoTitulo + $relleno))

    $hoja = [System.Drawing.Bitmap]::new([int]$ancho, [int]$alto, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($hoja)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::FromArgb(255, 96, 96, 96))

    $fuenteTitulo = [System.Drawing.Font]::new('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
    $fuentePie = [System.Drawing.Font]::new('Segoe UI', 12)
    $brochaBlanca = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::White)
    $brochaLienzo = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 252, 252, 252))
    $brochaMarco = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 200, 200, 200))

    $y = $relleno
    foreach ($grupo in $grupos) {
        $g.DrawString($grupo.Titulo, $fuenteTitulo, $brochaBlanca, $relleno, $y)
        $y += $altoTitulo
        $x = $relleno
        foreach ($lado in $grupo.Lados) {
            $zoom = if ($lado -ge 1024) { $zoomMaximo1024 } else { $zoomMaximo }
            $dibujado = [double]$lado * $zoom
            $esquinaY = $y + (280.0 - $dibujado) / 2
            $g.FillRectangle($brochaLienzo, $x, $esquinaY, $dibujado, $dibujado)
            $estado = $g.Save()
            if ($grupo.Forma) {
                $g.SetClip((Get-Forma -Tipo $grupo.Forma -Lado $dibujado))
            }
            $g.DrawImage((Get-Bitmap -Lado $lado), $x, $esquinaY, $dibujado, $dibujado)
            $g.Restore($estado)
            $g.DrawRectangle($brochaMarco, $x, $esquinaY, $dibujado, $dibujado)
            $pie = "$lado px"
            $g.DrawString($pie, $fuentePie, $brochaBlanca, $x, $y + 280 + 6)
            $x += $dibujado + $relleno
        }
        $y += 280 + $altoTitulo + $relleno
    }

    $g.Dispose()
    $brochaBlanca.Dispose()
    $brochaLienzo.Dispose()
    $brochaMarco.Dispose()
    $fuenteTitulo.Dispose()
    $fuentePie.Dispose()
    return $hoja
}

$densidades = [ordered]@{ 'mdpi' = 1; 'hdpi' = 1.5; 'xhdpi' = 2; 'xxhdpi' = 3; 'xxxhdpi' = 4 }
$mdpiBase = 48
$zonaSegura = 72.0 / 108.0
$generados = @()

Write-Host "Logo maestro: $archivoMaestro ($($script:origen.Width)x$($script:origen.Height), fondo $hexFondo)"

foreach ($densidad in $densidades.Keys) {
    $factor = $densidades[$densidad]

    $destino = Join-Path $RutaRaiz "android\app\src\main\res\mipmap-$densidad\ic_launcher.png"
    Save-Png (Get-Bitmap -Lado ([int][Math]::Round($mdpiBase * $factor))) $destino
    $generados += $destino

    $destino = Join-Path $RutaRaiz "android\app\src\main\res\mipmap-$densidad\ic_launcher_foreground.png"
    Save-Png (Get-Bitmap -Lado ([int][Math]::Round(108 * $factor)) -Fraccion $zonaSegura) $destino
    $generados += $destino
}

$rutaColor = Join-Path $RutaRaiz 'android\app\src\main\res\values\ic_launcher_background.xml'
@"
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">$hexFondo</color>
</resources>
"@ | Set-Content -Path $rutaColor -Encoding utf8

$rutaAdaptativo = Join-Path $RutaRaiz 'android\app\src\main\res\mipmap-anydpi-v26\ic_launcher.xml'
New-Carpeta $rutaAdaptativo
@"
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"@ | Set-Content -Path $rutaAdaptativo -Encoding utf8

$appIconSet = Join-Path $RutaRaiz 'ios\Runner\Assets.xcassets\AppIcon.appiconset'
$contenido = Get-Content -Raw (Join-Path $appIconSet 'Contents.json') | ConvertFrom-Json
$vistos = @{}
foreach ($entrada in $contenido.images) {
    if (-not $entrada.filename -or $vistos[$entrada.filename]) { continue }
    $vistos[$entrada.filename] = $true
    $puntos = [double]::Parse(($entrada.size -split 'x')[0])
    $escala = [double]::Parse(($entrada.scale -replace '[^0-9]', ''))
    $destino = Join-Path $appIconSet $entrada.filename
    Save-Png (Get-Bitmap -Lado ([int][Math]::Round($puntos * $escala))) $destino
    $generados += $destino
}

$rutaPrevia = Join-Path $RutaRaiz 'branding\previsualizacion_iconos.png'
Save-Png (Get-Previsualizacion) $rutaPrevia

Write-Host ''
foreach ($ruta in $generados) {
    $relativo = $ruta.Substring($RutaRaiz.Length).TrimStart('\')
    $verificacion = [System.Drawing.Image]::FromFile($ruta)
    $medida = "$($verificacion.Width)x$($verificacion.Height)"
    $formato = $verificacion.PixelFormat
    $verificacion.Dispose()
    Write-Host ("  {0,-70} {1,5} px  {2}" -f $relativo, $medida, $formato)
}
Write-Host ''
Write-Host "Total: $($generados.Count) PNG mas 2 XML de Android."
Write-Host "Previsualizacion: $rutaPrevia"
$script:origen.Dispose()