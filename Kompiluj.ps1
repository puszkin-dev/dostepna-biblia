param(
    [string]$Wyjscie,
    [string]$WindowsWinmd,
    [switch]$Spakuj
)

$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $compiler)) {
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not $WindowsWinmd) {
    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\UnionMetadata'
    $sdk = Get-ChildItem -LiteralPath $kits -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+$' -and (Test-Path (Join-Path $_.FullName 'Windows.winmd')) } |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if ($sdk) { $WindowsWinmd = Join-Path $sdk.FullName 'Windows.winmd' }
}
if (-not $WindowsWinmd -or -not (Test-Path -LiteralPath $WindowsWinmd -PathType Leaf)) {
    throw 'Do kompilacji potrzebny jest Windows SDK lub parametr -WindowsWinmd wskazujący plik UnionMetadata\Windows.winmd.'
}
$WindowsWinmd = (Resolve-Path -LiteralPath $WindowsWinmd).Path
$framework = Split-Path -Parent $compiler
$references = @(
    'System.Net.Http.dll', 'System.Web.Extensions.dll', 'System.Drawing.dll',
    'System.Windows.Forms.dll', 'System.Security.dll'
)
$references += 'WPF\System.Speech.dll', 'WPF\PresentationCore.dll', 'WPF\WindowsBase.dll',
    'System.Runtime.WindowsRuntime.dll', 'System.Runtime.dll' | ForEach-Object { Join-Path $framework $_ }
$references += $WindowsWinmd
$references = $references | ForEach-Object { "/r:$_" }

if (-not $Wyjscie) {
    $Wyjscie = Join-Path $PSScriptRoot 'wydanie\net48'
}

New-Item -ItemType Directory -Path $Wyjscie -Force | Out-Null
$source = Join-Path $PSScriptRoot 'DostepnaBiblia.cs'
$exe = Join-Path $Wyjscie 'Dostępna Biblia.exe'
& $compiler /nologo /target:winexe /platform:x86 /optimize+ /codepage:65001 "/out:$exe" $references $source
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'App.config') -Destination "$exe.config" -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Dokumentacja.txt') -Destination $Wyjscie

if ($Spakuj) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $folder = (Resolve-Path -LiteralPath $Wyjscie).Path.TrimEnd('\', '/')
    $archive = "$folder.zip"
    $expected = @('Dostępna Biblia.exe', 'Dostępna Biblia.exe.config', 'Dokumentacja.txt')
    $actual = @(Get-ChildItem -LiteralPath $folder -Force -Name)
    if (Compare-Object $expected $actual -CaseSensitive) {
        throw 'Folder wydania musi zawierać tylko plik EXE, konfigurację i dokumentację.'
    }
    [IO.Compression.ZipFile]::CreateFromDirectory(
        $folder, $archive, [IO.Compression.CompressionLevel]::Optimal, $false, [Text.Encoding]::UTF8)
    Write-Output $archive
} else {
    Write-Output $Wyjscie
}
