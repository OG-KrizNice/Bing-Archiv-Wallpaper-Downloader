function Get-BingOrdner {
    $downloads = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads')
    if ($null -ne $downloads) { $downloadPfad = $downloads.Self.Path }
    if (-not $downloadPfad) { $downloadPfad = Join-Path $env:USERPROFILE 'Downloads' }
    $daten = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Bing-Archiv'
    @{
        Daten = $daten
        Download = Join-Path $downloadPfad 'Bing-Archiv'
        VierK = Join-Path $daten '4K'
    }
}
