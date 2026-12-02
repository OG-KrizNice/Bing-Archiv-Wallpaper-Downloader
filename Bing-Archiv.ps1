# ============================================================
#  Bing-Archiv: Download (US) + Hochskalieren auf 4K
#  Start per Doppelklick auf Bing-Archiv-Start.bat
#  Einstellungen in config.ini (liegt im selben Ordner)
# ============================================================
param(
    [string]$WorkerListe = "",
    [string]$Konfigurationsdatei = "",
    [string]$Upscaler = "",
    [switch]$Fensterlos
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
if ($Fensterlos) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false) }
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }
Add-Type -AssemblyName System.Drawing

$ConfigPfad = Join-Path $PSScriptRoot "config.ini"
if ($Konfigurationsdatei) { $ConfigPfad = $Konfigurationsdatei }

function Lese-Config([string]$pfad) {
    $cfg = @{}
    foreach ($zeile in Get-Content -LiteralPath $pfad -Encoding UTF8) {
        $z = $zeile.Trim()
        if ($z -eq "" -or $z.StartsWith("#") -or $z.StartsWith(";")) { continue }
        $i = $z.IndexOf("=")
        if ($i -lt 1) { continue }
        $cfg[$z.Substring(0, $i).Trim()] = $z.Substring($i + 1).Trim()
    }
    return $cfg
}

function Hole($cfg, [string]$key, $standard) {
    if ($cfg.ContainsKey($key) -and $cfg[$key] -ne "") { return $cfg[$key] }
    return $standard
}

function Bereinige-Name([string]$text) {
    $t = $text -replace '[\\/:*?"<>|\r\n\t]', ' '
    $t = ($t -replace '\s+', ' ').Trim().TrimEnd('.')
    if ($t.Length -gt 100) { $t = $t.Substring(0, 100).Trim() }
    if ($t -eq "") { $t = "Bing" }
    return $t
}

function Jahr-Von([string]$name) {
    if ($name -match '^(\d{4})-\d{2}-\d{2}') { return $Matches[1] }
    return ""
}

# Liefert den Jahresordner (wird bei Bedarf angelegt) bzw. den Hauptordner
function Zielordner([string]$basis, [string]$name) {
    $j = Jahr-Von $name
    if ($j -eq "") { return $basis }
    $d = Join-Path $basis $j
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    return $d
}

# Verschiebt lose Dateien im Hauptordner in ihre Jahresordner
function Sortiere-Ordner([string]$pfad) {
    $n = 0
    foreach ($f in Get-ChildItem -LiteralPath $pfad -File) {
        $j = Jahr-Von $f.Name
        if ($j -eq "") { continue }
        $d = Join-Path $pfad $j
        New-Item -ItemType Directory -Force -Path $d | Out-Null
        $ziel = Join-Path $d $f.Name
        if (Test-Path -LiteralPath $ziel) { continue }
        Move-Item -LiteralPath $f.FullName -Destination $ziel
        $n++
    }
    return $n
}

# Verkleinert ein Bild (falls noetig) auf die Zielgroesse und speichert es als jpg oder png
function Verkleinere-Und-Speichere([string]$quelle, [string]$ziel, [int]$nb, [int]$nh, [string]$format, [int]$qual) {
    $src = [System.Drawing.Image]::FromFile($quelle)
    $bmp = $null
    try {
        $out = $src
        if ($src.Width -gt $nb -or $src.Height -gt $nh) {
            $bmp = New-Object System.Drawing.Bitmap($nb, $nh)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $ia = New-Object System.Drawing.Imaging.ImageAttributes
            $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
            $rect = New-Object System.Drawing.Rectangle(0, 0, $nb, $nh)
            $g.DrawImage($src, $rect, 0, 0, $src.Width, $src.Height, [System.Drawing.GraphicsUnit]::Pixel, $ia)
            $g.Dispose()
            $out = $bmp
        }
        if ($format -eq "png") {
            $out.Save($ziel, [System.Drawing.Imaging.ImageFormat]::Png)
        } else {
            $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
            $ep = New-Object System.Drawing.Imaging.EncoderParameters(1)
            $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]$qual)
            $out.Save($ziel, $codec, $ep)
        }
    }
    finally {
        if ($bmp) { $bmp.Dispose() }
        $src.Dispose()
    }
}

# Bildname aus der Original-Bing-Adresse, z. B. "NorthernCardinal" aus OHR.NorthernCardinal_EN-US123_1920x1080.jpg
function Bild-Name($adresse) {
    if ($adresse -and ([string]$adresse) -match 'OHR\.([A-Za-z0-9\-]+?)_') { return $Matches[1] }
    return ""
}

# Prueft, ob ein Bild eines anderen Marktes dasselbe Foto ist wie das Bild des ersten Marktes am selben Tag
function Ist-Gleiches-Bild($e, $b) {
    $n1 = Bild-Name $e.bing_url
    $n2 = Bild-Name $b.bing_url
    if ($n1 -ne "" -and $n2 -ne "") { return ($n1 -eq $n2) }
    # Sonst: Dateigroesse per Kurzabfrage (ohne das Bild zu laden) vergleichen
    try {
        $h1 = Invoke-WebRequest -Uri $e.url -Method Head -UseBasicParsing
        $h2 = Invoke-WebRequest -Uri $b.url -Method Head -UseBasicParsing
        $l1 = [long][string]$h1.Headers["Content-Length"]
        $l2 = [long][string]$h2.Headers["Content-Length"]
        return ($l1 -gt 0 -and $l1 -eq $l2)
    }
    catch { return $false }
}

if (-not (Test-Path -LiteralPath $ConfigPfad)) {
    Write-Host "config.ini nicht gefunden: $ConfigPfad" -ForegroundColor Red
    exit 1
}
$cfg = Lese-Config $ConfigPfad

$DownloadPfad = Hole $cfg "DownloadPfad" "D:\Bilder\bing"
$UpscalePfad  = Hole $cfg "UpscalePfad" "E:\Bing_Archive_4k"
$Exe          = Hole $cfg "RealEsrganExe" "C:\realesrgan\realesrgan-ncnn-vulkan.exe"
if ($Upscaler) { $Exe = $Upscaler }
$ModellPfad   = Hole $cfg "ModellPfad" ""
$Modell       = Hole $cfg "Modell" "realesrgan-x4plus"
$Format       = (Hole $cfg "Format" "jpg").ToLower()
$Kachel       = [int](Hole $cfg "Kachel" "0")
$JpgQual      = [int](Hole $cfg "JpgQualitaet" "95")
$ZielB        = [int](Hole $cfg "ZielBreite" "3840")
$ZielH        = [int](Hole $cfg "ZielHoehe" "2160")
$Fenster      = [Math]::Max(1, [Math]::Min(3, [int](Hole $cfg "ParallelFenster" "2")))
$TmpPfad      = Join-Path $UpscalePfad "_tmp"

# ------------------------------------------------------------
#  Worker-Modus: arbeitet eine Liste von Bildern ab
# ------------------------------------------------------------
if ($WorkerListe -ne "") {
    $dateien = Get-Content -LiteralPath $WorkerListe -Encoding UTF8 | Where-Object { $_.Trim() -ne "" }
    $gesamt = @($dateien).Count
    $nr = 0
    foreach ($quelle in $dateien) {
        $nr++
        $name = [IO.Path]::GetFileNameWithoutExtension($quelle)
        $endung = [IO.Path]::GetExtension($quelle)
        Write-Host ("[{0}/{1}] {2}" -f $nr, $gesamt, $name)
        try {
            $img = [System.Drawing.Image]::FromFile($quelle)
            $b = $img.Width; $h = $img.Height
            $img.Dispose()

            if ($b -ge $ZielB -and $h -ge $ZielH) {
                # Schon 4K: nur kopieren
                Copy-Item -LiteralPath $quelle -Destination (Join-Path (Zielordner $UpscalePfad $name) ($name + $endung)) -Force
                Write-Host "   schon 4K, kopiert" -ForegroundColor DarkGray
                continue
            }

            # Das Modell ist fuer Faktor 4 gebaut (Faktor 2 und 3 erzeugen Kacheln).
            # Darum immer x4 rechnen und danach selbst sauber auf die Zielgroesse verkleinern.
            $faktor = 4
            $skal = [Math]::Max($ZielB / $b, $ZielH / $h)
            $neuB = [int][Math]::Ceiling($b * $skal)
            $neuH = [int][Math]::Ceiling($h * $skal)

            $tmp = Join-Path $TmpPfad ([Guid]::NewGuid().ToString("N") + ".png")
            $args = @("-i", $quelle, "-o", $tmp, "-n", $Modell, "-s", $faktor, "-t", $Kachel, "-f", "png")
            if ($ModellPfad -ne "") { $args += @("-m", $ModellPfad) }

            # Real-ESRGAN schreibt normale Statusmeldungen in den Fehlerkanal (stderr).
            # Darum hier "Stop" kurz abschalten, sonst wird jede Meldung als Fehler gewertet.
            $vorher = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            & $Exe @args 2>&1 | Out-Null
            $code = $LASTEXITCODE
            $ErrorActionPreference = $vorher
            if ($code -ne 0 -or -not (Test-Path -LiteralPath $tmp)) {
                throw "Real-ESRGAN Fehlercode $code"
            }
            $tmp2 = Join-Path $TmpPfad ([Guid]::NewGuid().ToString("N") + "." + $Format)
            Verkleinere-Und-Speichere $tmp $tmp2 $neuB $neuH $Format $JpgQual
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            Move-Item -LiteralPath $tmp2 -Destination (Join-Path (Zielordner $UpscalePfad $name) ($name + "." + $Format)) -Force
            Write-Host ("   {0}x{1} -> {2}x{3} fertig" -f $b, $h, $neuB, $neuH) -ForegroundColor Green
        }
        catch {
            Write-Host ("   FEHLER: " + $_.Exception.Message) -ForegroundColor Red
            Add-Content -LiteralPath (Join-Path $UpscalePfad "fehler.log") -Value ("{0}  {1}  {2}" -f (Get-Date -Format "s"), $quelle, $_.Exception.Message)
        }
    }
    Write-Host "Fertig." -ForegroundColor Green
    Start-Sleep -Seconds 3
    exit 0
}

# ------------------------------------------------------------
#  Hauptprogramm
# ------------------------------------------------------------
Write-Host "=== Bing-Archiv (US) ===" -ForegroundColor Cyan
Write-Host "Download-Ordner : $DownloadPfad"
Write-Host "4K-Ordner       : $UpscalePfad"
Write-Host ""

New-Item -ItemType Directory -Force -Path $DownloadPfad | Out-Null
New-Item -ItemType Directory -Force -Path $UpscalePfad | Out-Null

# Bereits vorhandene lose Dateien in Jahresordner sortieren
if ((Hole $cfg "SortiereNachJahren" "ja") -eq "ja") {
    Write-Host "Sortiere vorhandene Bilder in Jahresordner ..." -ForegroundColor Cyan
    $a = Sortiere-Ordner $DownloadPfad
    $b = Sortiere-Ordner $UpscalePfad
    Write-Host ("Verschoben: {0} Originale, {1} 4K-Bilder." -f $a, $b)
    Write-Host ""
}

# ---------------- Teil 1: Download ----------------
if ((Hole $cfg "Download" "ja") -eq "ja") {
    # Alle verfuegbaren Laender-Archive. Der Schluessel ist der Name in der config.ini
    # nach "Markt_" (z. B. Markt_DE=ja). Aus dem Schluessel wird die Kennung im Dateinamen.
    $marktListe = @(
        @{ Schluessel = "US";    Url = "https://bing.npanuhin.me/US/en.json" },
        @{ Schluessel = "DE";    Url = "https://bing.npanuhin.me/DE/de.json" },
        @{ Schluessel = "GB";    Url = "https://bing.npanuhin.me/GB/en.json" },
        @{ Schluessel = "CA_EN"; Url = "https://bing.npanuhin.me/CA/en.json" },
        @{ Schluessel = "CA_FR"; Url = "https://bing.npanuhin.me/CA/fr.json" },
        @{ Schluessel = "FR";    Url = "https://bing.npanuhin.me/FR/fr.json" },
        @{ Schluessel = "ES";    Url = "https://bing.npanuhin.me/ES/es.json" },
        @{ Schluessel = "IT";    Url = "https://bing.npanuhin.me/IT/it.json" },
        @{ Schluessel = "IN";    Url = "https://bing.npanuhin.me/IN/en.json" },
        @{ Schluessel = "JP";    Url = "https://bing.npanuhin.me/JP/ja.json" },
        @{ Schluessel = "CN";    Url = "https://bing.npanuhin.me/CN/zh.json" },
        @{ Schluessel = "BR";    Url = "https://bing.npanuhin.me/BR/pt.json" },
        @{ Schluessel = "ROW";   Url = "https://bing.npanuhin.me/ROW/en.json" }
    )

    $aktive = @()
    foreach ($m in $marktListe) {
        if ((Hole $cfg ("Markt_" + $m.Schluessel) "nein").ToLower() -eq "ja") { $aktive += , $m }
    }
    # Alte config.ini mit "Maerkte=US,DE" weiter unterstuetzen
    if ($aktive.Count -eq 0 -and $cfg.ContainsKey("Maerkte")) {
        $altListe = @($cfg["Maerkte"] -split '[,; ]+' | ForEach-Object { $_.ToUpper() })
        foreach ($m in $marktListe) { if ($altListe -contains $m.Schluessel) { $aktive += , $m } }
    }
    if ($aktive.Count -eq 0) {
        Write-Host "In der config.ini ist kein Land eingeschaltet (Markt_US=ja usw.). Download wird uebersprungen." -ForegroundColor Yellow
    }
    else {
    Write-Host ("Aktive Laender: " + (($aktive | ForEach-Object { $_.Schluessel }) -join ", ")) -ForegroundColor Cyan

    # Bereits vorhandene Bilder als "Datum|Kennung" merken (auch in Jahresordnern).
    # Dateien ohne Kennung am Ende zaehlen als US.
    $vorhanden = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($f in Get-ChildItem -LiteralPath $DownloadPfad -File -Recurse) {
        if ($f.Name -match '^(\d{4}-\d{2}-\d{2}) .*\[([A-Za-z0-9\-]{2,8})\]\.[A-Za-z0-9]+$') {
            [void]$vorhanden.Add(("{0}|{1}" -f $Matches[1], $Matches[2].ToUpper()))
        }
        elseif ($f.Name -match '^(\d{4}-\d{2}-\d{2})') {
            [void]$vorhanden.Add(("{0}|US" -f $Matches[1]))
        }
    }
    # Bereits als doppelt erkannte Bilder (aus frueheren Laeufen) nicht erneut pruefen
    $dupDatei = Join-Path $DownloadPfad "_duplikate.txt"
    if (Test-Path -LiteralPath $dupDatei) {
        foreach ($zeile in Get-Content -LiteralPath $dupDatei -Encoding UTF8) {
            if ($zeile.Trim() -ne "") { [void]$vorhanden.Add($zeile.Trim().ToUpper()) }
        }
    }
    $dupPruefen = (Hole $cfg "DuplikatePruefen" "ja") -eq "ja"
    $basis = @{}   # Datum -> Eintraege der Laender, die in diesem Lauf schon verarbeitet wurden

    Write-Host ("Bereits vorhandene Bilder im Download-Ordner: {0}" -f $vorhanden.Count)
    Write-Host ""

    $partDatei = Join-Path $DownloadPfad "_download.part"
    $gesamtOk = 0; $gesamtFail = 0

    foreach ($m in $aktive) {
        $markt = $m.Schluessel.Replace("_", "-")
        $kennung = $markt
        Write-Host ("=== Land {0}: lade Archivliste ..." -f $markt) -ForegroundColor Cyan

        $web = Invoke-WebRequest -Uri $m.Url -UseBasicParsing
        $text = [Text.Encoding]::UTF8.GetString($web.RawContentStream.ToArray())
        $geparst = ConvertFrom-Json -InputObject $text
        $eintraege = @($geparst | ForEach-Object { $_ })
        Write-Host ("Archiv {0} enthaelt {1} Bilder." -f $markt, $eintraege.Count)

        $fehlend = @($eintraege | Where-Object { $_.date -and $_.url -and -not $vorhanden.Contains(("{0}|{1}" -f $_.date, $markt)) })
        Write-Host ("Neu herunterzuladen ({0}): {1}" -f $markt, $fehlend.Count) -ForegroundColor Cyan

        # Bilder, die dasselbe Foto wie in einem schon verarbeiteten Land zeigen, ueberspringen
        if ($basis.Count -gt 0 -and $dupPruefen -and $fehlend.Count -gt 0) {
            Write-Host "Pruefe, welche Bilder schon aus einem anderen Land vorhanden sind ..." -ForegroundColor Cyan
            $doppelteDaten = New-Object 'System.Collections.Generic.HashSet[string]'
            $dup = 0; $k = 0
            foreach ($e in $fehlend) {
                $k++
                $liste = $basis[[string]$e.date]
                $gleich = $false
                if ($liste) {
                    foreach ($b in $liste) {
                        if (Ist-Gleiches-Bild $e $b) { $gleich = $true; break }
                    }
                }
                if ($gleich) {
                    $dup++
                    $schluessel = "{0}|{1}" -f $e.date, $markt
                    [void]$vorhanden.Add($schluessel)
                    Add-Content -LiteralPath $dupDatei -Value $schluessel -Encoding UTF8
                    [void]$doppelteDaten.Add([string]$e.date)
                }
                if ($k % 250 -eq 0) { Write-Host ("  geprueft: {0}/{1}" -f $k, $fehlend.Count) }
            }
            $fehlend = @($fehlend | Where-Object { -not $doppelteDaten.Contains([string]$_.date) })
            Write-Host ("Doppelt (gleiches Foto wie in einem anderen Land): {0} uebersprungen, {1} bleiben." -f $dup, $fehlend.Count) -ForegroundColor Cyan
        }

        # Eintraege dieses Landes fuer den Vergleich mit den folgenden Laendern merken
        foreach ($x in $eintraege) {
            if (-not $x.date) { continue }
            $d = [string]$x.date
            if (-not $basis.ContainsKey($d)) { $basis[$d] = New-Object System.Collections.ArrayList }
            [void]$basis[$d].Add($x)
        }

        $i = 0; $ok = 0; $fail = 0
        foreach ($e in $fehlend) {
            $i++
            $titel = $e.title
            if (-not $titel) { $titel = ([string]$e.description -split "`n")[0] }
            $titel = Bereinige-Name $titel
            $endung = [IO.Path]::GetExtension(([Uri]$e.url).AbsolutePath)
            if (-not $endung) { $endung = ".jpg" }
            $dateiname = "{0} - {1} [{2}]{3}" -f $e.date, $titel, $kennung, $endung
            $ziel = Join-Path (Zielordner $DownloadPfad $dateiname) $dateiname

            $geschafft = $false
            for ($versuch = 1; $versuch -le 3 -and -not $geschafft; $versuch++) {
                try {
                    Invoke-WebRequest -Uri $e.url -OutFile $partDatei -UseBasicParsing
                    Move-Item -LiteralPath $partDatei -Destination $ziel -Force
                    $geschafft = $true
                }
                catch {
                    Start-Sleep -Seconds (2 * $versuch)
                }
            }
            if ($geschafft) {
                $ok++
                Write-Host ("[{0} {1}/{2}] {3}" -f $markt, $i, $fehlend.Count, (Split-Path $ziel -Leaf))
            } else {
                $fail++
                Write-Host ("[{0} {1}/{2}] FEHLER bei {3}" -f $markt, $i, $fehlend.Count, $e.date) -ForegroundColor Red
                Add-Content -LiteralPath (Join-Path $DownloadPfad "download-fehler.log") -Value ("{0}  {1}  {2}  {3}" -f (Get-Date -Format "s"), $markt, $e.date, $e.url)
            }
        }
        Write-Host ("Land {0} fertig: {1} neu, {2} Fehler." -f $markt, $ok, $fail) -ForegroundColor Green
        Write-Host ""
        $gesamtOk += $ok; $gesamtFail += $fail
    }
    if (Test-Path -LiteralPath $partDatei) { Remove-Item -LiteralPath $partDatei -Force }
    Write-Host ("Download komplett: {0} neu, {1} Fehler." -f $gesamtOk, $gesamtFail) -ForegroundColor Green
    Write-Host ""
    }
}

# ---------------- Teil 2: Hochskalieren ----------------
if ((Hole $cfg "Hochskalieren" "ja") -ne "ja") {
    Write-Host "Hochskalieren ist in der config.ini ausgeschaltet. Ende."
    exit 0
}

if (-not (Test-Path -LiteralPath $Exe)) {
    Write-Host "Real-ESRGAN nicht gefunden: $Exe" -ForegroundColor Red
    Write-Host "Bitte RealEsrganExe in der config.ini anpassen." -ForegroundColor Red
    exit 1
}

New-Item -ItemType Directory -Force -Path $TmpPfad | Out-Null
Get-ChildItem -LiteralPath $TmpPfad -File -ErrorAction SilentlyContinue | Remove-Item -Force

$kopiere4k = (Hole $cfg "KopiereBereits4K" "ja") -eq "ja"

# Optional: 4K-Bilder ab einem Zeitpunkt loeschen, damit sie neu erzeugt werden
$ab = Hole $cfg "NeuErzeugenAb" ""
if ($ab -ne "") {
    try {
        $grenze = [datetime]::ParseExact($ab, "yyyy-MM-dd HH:mm", [Globalization.CultureInfo]::InvariantCulture)
        $alt = @(Get-ChildItem -LiteralPath $UpscalePfad -File -Recurse | Where-Object {
            $_.DirectoryName -ne $TmpPfad -and $_.LastWriteTime -ge $grenze -and $_.Extension -match '^\.(jpg|jpeg|png)$'
        })
        Write-Host ("NeuErzeugenAb {0}: loesche {1} 4K-Bilder, sie werden neu erzeugt ..." -f $ab, $alt.Count) -ForegroundColor Yellow
        $alt | Remove-Item -Force
    }
    catch {
        Write-Host "NeuErzeugenAb hat ein falsches Format. Erwartet: 2026-11-24 22:30" -ForegroundColor Red
        exit 1
    }
}

# Was liegt im 4K-Ordner schon?
$fertig = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($f in Get-ChildItem -LiteralPath $UpscalePfad -File -Recurse | Where-Object { $_.DirectoryName -ne $TmpPfad }) {
    [void]$fertig.Add([IO.Path]::GetFileNameWithoutExtension($f.Name))
}

$erlaubt = @(".jpg", ".jpeg", ".png", ".bmp", ".webp")
$aufgaben = New-Object System.Collections.Generic.List[string]
foreach ($f in Get-ChildItem -LiteralPath $DownloadPfad -File -Recurse | Where-Object { $erlaubt -contains $_.Extension.ToLower() }) {
    $basis = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    if ($fertig.Contains($basis)) { continue }
    if (-not $kopiere4k) {
        try {
            $img = [System.Drawing.Image]::FromFile($f.FullName)
            $gross = ($img.Width -ge $ZielB -and $img.Height -ge $ZielH)
            $img.Dispose()
            if ($gross) { continue }
        } catch { }
    }
    $aufgaben.Add($f.FullName)
}

Write-Host ("Zu bearbeiten: {0} Bilder, {1} parallele Worker." -f $aufgaben.Count, $Fenster) -ForegroundColor Cyan
if ($aufgaben.Count -eq 0) {
    Write-Host "Nichts zu tun. Alles ist schon im 4K-Ordner."
    exit 0
}

# Aufgaben reihum auf die Fenster verteilen
$listen = @()
for ($n = 0; $n -lt $Fenster; $n++) { $listen += , (New-Object System.Collections.Generic.List[string]) }
for ($n = 0; $n -lt $aufgaben.Count; $n++) { $listen[$n % $Fenster].Add($aufgaben[$n]) }

$prozesse = @()
for ($n = 0; $n -lt $Fenster; $n++) {
    if ($listen[$n].Count -eq 0) { continue }
    $listeDatei = Join-Path $TmpPfad ("liste_{0}.txt" -f ($n + 1))
    Set-Content -LiteralPath $listeDatei -Value $listen[$n] -Encoding UTF8
    $argumente = @(
        "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", ('"{0}"' -f $PSCommandPath),
        "-WorkerListe", ('"{0}"' -f $listeDatei),
        "-Konfigurationsdatei", ('"{0}"' -f $ConfigPfad),
        "-Upscaler", ('"{0}"' -f $Exe)
    )
    if ($Fensterlos) {
        if (-not ('BingProzess' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'Bing-Prozess.cs') }
        $argumente += @('-Fensterlos')
        $p = New-Object BingProzess(($argumente -join ' '), $PSScriptRoot, ("[Worker {0}] " -f ($n + 1)))
    } else {
        $p = Start-Process -FilePath 'powershell.exe' -PassThru -ArgumentList $argumente
    }
    $prozesse += $p
}

Write-Host "Worker laufen, bitte warten ..." -ForegroundColor Cyan
$workerFehler = $false
if ($Fensterlos) {
    $offen = [Collections.Generic.List[BingProzess]]::new()
    foreach ($p in $prozesse) { $offen.Add($p) }
    try {
        while ($offen.Count -gt 0) {
            for ($n = $offen.Count - 1; $n -ge 0; $n--) {
                $p = $offen[$n]
                if ($p.HasExited) {
                    if ($p.Finish() -ne 0) { $workerFehler = $true }
                    [Console]::Write($p.ReadOutput())
                    $offen.RemoveAt($n)
                } else {
                    [Console]::Write($p.ReadOutput())
                }
            }
            if ($offen.Count -gt 0) { Start-Sleep -Milliseconds 100 }
        }
    } finally { $prozesse | ForEach-Object { $_.Dispose() } }
} else {
    $prozesse | ForEach-Object { $_.WaitForExit() }
}

Get-ChildItem -LiteralPath $TmpPfad -File -ErrorAction SilentlyContinue | Remove-Item -Force
Write-Host ""
Write-Host "ALLES FERTIG." -ForegroundColor Green
if (Test-Path -LiteralPath (Join-Path $UpscalePfad "fehler.log")) {
    Write-Host "Es gab Fehler, siehe fehler.log im 4K-Ordner." -ForegroundColor Yellow
}
if ($workerFehler) {
    Write-Host "Mindestens ein Worker wurde mit einem Fehler beendet." -ForegroundColor Red
    exit 1
}
