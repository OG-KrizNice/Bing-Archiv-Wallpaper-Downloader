$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $PSScriptRoot 'Bing-Archiv.exe'
$scripts = @('Bing-Archiv-Fenster.ps1', 'Bing-Archiv.ps1', 'Windows-Ordner.ps1', 'Real-ESRGAN.ps1',
    'Galerie.ps1', 'Fortschritt.ps1', 'Bing-Prozess.cs', 'Design.ps1')
$resources = foreach ($script in $scripts) {
    '/resource:{0},{1}' -f (Join-Path $PSScriptRoot $script), $script
}
& $compiler /nologo /target:winexe /reference:System.Windows.Forms.dll "/out:$exe" @resources (Join-Path $PSScriptRoot 'Bing-Archiv-Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw 'Die EXE konnte nicht erstellt werden.' }
Write-Output $exe
