$RealEsrganDateiname = 'realesrgan-ncnn-vulkan.exe'

function Find-RealEsrgan([string]$ordner) {
    if (-not (Test-Path -LiteralPath $ordner -PathType Container)) { return }
    foreach ($exe in Get-ChildItem -LiteralPath $ordner -Filter $RealEsrganDateiname -File -Recurse) {
        $modell = Join-Path $exe.DirectoryName 'models\realesrgan-x4plus'
        if ((Test-Path -LiteralPath "$modell.bin" -PathType Leaf) -and
            (Test-Path -LiteralPath "$modell.param" -PathType Leaf)) { return $exe.FullName }
    }
}

function Get-VerwaltetesRealEsrgan([string]$speicher) {
    if (-not (Test-Path -LiteralPath $speicher -PathType Container)) { return }
    foreach ($version in Get-ChildItem -LiteralPath $speicher -Directory |
        Where-Object Name -Match '^\d+$' | Sort-Object { [long]$_.Name } -Descending) {
        $exe = Find-RealEsrgan $version.FullName
        if ($exe) { return $exe }
    }
}

function Update-RealEsrgan([string]$speicher) {
    $ProgressPreference = 'SilentlyContinue'
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $repo = 'xinntao/Real-ESRGAN'
    $paket = $null
    $anfrage = @{ UseBasicParsing = $true; TimeoutSec = 20; UserAgent = 'Bing-Archiv' }
    for ($seite = 1; -not $paket; $seite++) {
        $antwort = Invoke-WebRequest "https://api.github.com/repos/$repo/releases?per_page=30&page=$seite" @anfrage
        $releases = ConvertFrom-Json -InputObject $antwort.Content
        if (-not $releases) { break }
        $paket = $releases | Where-Object { -not $_.draft -and -not $_.prerelease } |
            ForEach-Object { $_.assets } | Where-Object {
                $_.name -match '^realesrgan-ncnn-vulkan-.*-windows\.zip$' -and
                $_.browser_download_url -like "https://github.com/$repo/releases/download/*"
            } | Select-Object -First 1
        if ($releases.Count -lt 30) { break }
    }
    if (-not $paket) { throw 'Kein offizielles Windows-Paket gefunden.' }

    $ziel = Join-Path $speicher ([string][long]$paket.id)
    if (Find-RealEsrgan $ziel) { return }
    $temp = Join-Path $speicher ('download-' + [guid]::NewGuid().ToString('N'))
    $zip = Join-Path $temp 'Real-ESRGAN.zip'
    $entpackt = Join-Path $temp 'Paket'
    try {
        [void][IO.Directory]::CreateDirectory($temp)
        $anfrage.TimeoutSec = 180
        Invoke-WebRequest $paket.browser_download_url @anfrage -OutFile $zip
        if ($paket.digest -match '^sha256:([a-f0-9]{64})$' -and
            (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Matches[1]) {
            throw 'Die SHA-256-Pruefsumme des Downloads stimmt nicht.'
        }
        Expand-Archive -LiteralPath $zip -DestinationPath $entpackt
        if (-not (Find-RealEsrgan $entpackt)) { throw 'EXE oder Standardmodell fehlt im Windows-Paket.' }
        if (Test-Path -LiteralPath $ziel) {
            if (Find-RealEsrgan $ziel) { return }
            [IO.Directory]::Move($ziel, ($ziel + '-defekt-' + [guid]::NewGuid().ToString('N')))
        }
        try { [IO.Directory]::Move($entpackt, $ziel) }
        catch { if (-not (Find-RealEsrgan $ziel)) { throw } }
    }
    finally {
        if ([IO.Directory]::Exists($temp)) { [IO.Directory]::Delete($temp, $true) }
    }
}
