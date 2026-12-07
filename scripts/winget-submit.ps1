# Envía una versión publicada en GitHub Releases a microsoft/winget-pkgs con komac.
# Genera los manifiestos a partir de la versión ya publicada en winget, los ajusta y los envía:
#   - quita AppsAndFeaturesEntries[].DisplayVersion cuando es igual a PackageVersion
#     (los moderadores de winget piden no repetirlo).
# Uso: ./scripts/winget-submit.ps1 -Tag v1.6.3 [-DryRun] [-SkipPrCheck]
# Requiere el token en $env:GITHUB_TOKEN (PAT clásico con "public_repo") y un fork de winget-pkgs.
param(
    [Parameter(Mandatory)][string]$Tag,
    [switch]$DryRun,
    [switch]$SkipPrCheck,   # solo para pruebas: no avisa si ya existe un PR de esa versión
    [string]$KomacVersion = '2.17.2'
)
$ErrorActionPreference = 'Stop'
$id = 'sardilac.TaskbarPanels'
$version = $Tag.TrimStart('v')
$url = "https://github.com/sardilac/taskbar-panels/releases/download/$Tag/TaskbarPanels-Setup-$Tag-x64.exe"
if (-not $env:GITHUB_TOKEN) { throw 'Falta $env:GITHUB_TOKEN' }

$work = Join-Path ([IO.Path]::GetTempPath()) "winget-$id-$version"
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory $work | Out-Null

$komac = Join-Path $work 'komac.exe'
Invoke-WebRequest "https://github.com/russellbanks/Komac/releases/download/v$KomacVersion/komac-$KomacVersion-x86_64-pc-windows-msvc.exe" -OutFile $komac

# 1. Generar los manifiestos sin enviarlos
$out = Join-Path $work 'out'
$updateArgs = @('update', $id, '--version', $version, '--urls', $url,
    '--release-notes-url', "https://github.com/sardilac/taskbar-panels/releases/tag/$Tag", '--exit', '-o', $out)
if ($SkipPrCheck) { $updateArgs += '--skip-pr-check' }
& $komac @updateArgs
if ($LASTEXITCODE) { throw "komac update falló ($LASTEXITCODE)" }
$dir = Join-Path $out "manifests/s/sardilac/TaskbarPanels/$version"
$installer = Join-Path $dir "$id.installer.yaml"
if (-not (Test-Path $installer)) { throw "komac no generó $installer" }

# 2. Quitar DisplayVersion si coincide con PackageVersion
$v = [regex]::Escape($version)
$text = [IO.File]::ReadAllText($installer)
$fixed = [regex]::Replace($text, "(?m)^(\s*)- DisplayVersion: '?$v'?\r?\n\1  (?=\S)", '$1- ')   # primer campo de la entrada
$fixed = [regex]::Replace($fixed, "(?m)^\s+DisplayVersion: '?$v'?\r?\n", '')                  # campo intermedio
if ($fixed -match "(?m)^\s*-?\s*DisplayVersion: '?$v'?\s*$") { throw 'No se pudo quitar DisplayVersion' }
if ($fixed -ne $text) {
    [IO.File]::WriteAllText($installer, $fixed)
    Write-Host 'DisplayVersion quitado del manifiesto del instalador'
}
Get-Content $installer

# 3. Enviar el PR
$submitArgs = @('submit', $dir, '--yes')
if ($DryRun) { $submitArgs += '--dry-run' }
& $komac @submitArgs
if ($LASTEXITCODE) { throw "komac submit falló ($LASTEXITCODE)" }
