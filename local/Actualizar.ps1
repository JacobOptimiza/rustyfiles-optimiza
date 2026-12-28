#requires -Version 7.5
[CmdletBinding()]
param([switch]$SoloPrueba, [switch]$Restaurar)
$ErrorActionPreference = 'Stop'
if ($SoloPrueba -and $Restaurar) { throw 'Elige una sola operación.' }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') { throw 'Solo Windows x64.' }
$repo = 'JacobOptimiza/rustyfiles-optimiza'
$root = Join-Path $env:LOCALAPPDATA 'rustyfiles'
$exe = Join-Path $root 'current/rustyfiles.exe'
$store = Join-Path $root 'optimiza'
$meta = ([xml](Get-Content "$root/current/sq.version" -Raw)).package.metadata
$v = [string]$meta.version
if ($meta.id -ne 'rustyfiles' -or $v -notmatch '^\d+\.\d+\.\d+$' -or !(Test-Path $exe -PathType Leaf)) {
    throw 'Comprueba la instalación oficial de RustyFiles.'
}
if (!$SoloPrueba -and (Test-Path "$store/private.lock")) { throw 'Compilación privada protegida.' }
$backup = "$store/$v.previous.exe"
$stamp = "$store/$v.installed"
function Get-Digest([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Assert-X64([string]$Path) {
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'Cabecera DOS inválida.' }
        $reader.BaseStream.Position = 60
        $reader.BaseStream.Position = $reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw 'Se esperaba un ejecutable x64.' }
    } finally { $reader.Dispose() }
    if ([Diagnostics.FileVersionInfo]::GetVersionInfo($Path).FileVersion -ne $v) { throw 'Versión incompatible.' }
}
Assert-X64 $exe
$before = Get-Digest $exe
$tmp = [IO.Directory]::CreateTempSubdirectory('rf-optimiza-').FullName
try {
    if ($Restaurar) {
        $bin = $backup
        if (!(Test-Path $stamp) -or (Get-Content $stamp -TotalCount 1) -ne "$before $(Get-Digest $backup)") {
            throw 'Respaldo ausente o ejecutable modificado desde la actualización.'
        }
    } else {
        if (!(Get-Command gh -CommandType Application -ErrorAction Ignore)) { throw 'Instala GitHub CLI y ejecuta gh auth login.' }
        $tags = @(gh api --paginate "repos/$repo/releases?per_page=100" --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')
        if ($LASTEXITCODE) { throw 'No se pudieron consultar las versiones. Comprueba gh auth status.' }
        $tag = $tags | Where-Object { $_ -cmatch "^opt-$([regex]::Escape($v))-([1-9][0-9]*)$" } |
            Sort-Object { [long]($_ -replace '.*-', '') } -Descending | Select-Object -First 1
        if (!$tag) { throw "No hay una actualización compatible con $v." }
        if (!$SoloPrueba -and (Test-Path $stamp)) {
            $saved = @(Get-Content $stamp)
            if ($saved.Count -eq 2 -and $saved[1] -eq $tag -and $saved[0].StartsWith("$before ")) {
                Write-Host "Ya al día ($tag)."
                return
            }
        }
        $name = "rustyfiles-optimiza-$($tag.Substring(4))-x64.zip"
        $zip = Join-Path $tmp $name
        gh release download $tag -R $repo -p $name -p "$name.sha256" -D $tmp
        if ($LASTEXITCODE) { throw 'Error de descarga.' }
        if ((Get-Content "$zip.sha256" -Raw).Trim() -ne "$(Get-Digest $zip)  $name") { throw 'SHA-256 incorrecto.' }
        gh attestation verify $zip -R $repo --signer-workflow "$repo/.github/workflows/optimiza-release.yml" --source-ref "refs/tags/$tag"
        if ($LASTEXITCODE) { throw 'Procedencia no verificada.' }
        $bin = Join-Path $tmp 'rustyfiles.exe'
        $archive = [IO.Compression.ZipFile]::OpenRead($zip)
        try { [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('rustyfiles.exe'), $bin) }
        finally { $archive.Dispose() }
        Write-Host "Descarga verificada $tag"
    }
    Assert-X64 $bin
    $after = Get-Digest $bin
    if ($SoloPrueba) { Write-Host "Ejecutable compatible $after"; return }
    if ($before -eq $after) { Write-Host 'Ya al día.'; return }
    New-Item -ItemType Directory -Force $store | Out-Null
    $stage = Join-Path $store ([guid]::NewGuid().ToString() + '.new')
    try {
        Copy-Item -LiteralPath $bin -Destination $stage
        if ((Get-Digest $stage) -ne $after -or (Get-Digest $exe) -ne $before) { throw 'Cambio concurrente. Reintenta.' }
        if ($Restaurar) {
            [IO.File]::Replace($stage, $exe, "$store/$v.replaced.exe")
        } else {
            [IO.File]::Replace($stage, $exe, $backup)
            "$after $before", $tag | Set-Content $stamp
        }
    } finally { if (Test-Path $stage) { Remove-Item -LiteralPath $stage } }
    if ((Get-Digest $exe) -ne $after) { throw 'Revisa la instalación y el respaldo.' }
    Write-Host 'Cambio verificado. Cierra y vuelve a abrir RustyFiles y el dock para cargarlo.'
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
