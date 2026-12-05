# ============================================================
#  Bing-Archiv: Konfigurationsfenster
#  Start per Doppelklick auf Bing-Archiv-Fenster.bat
#  Liest und schreibt die config.ini unter Dokumente\Bing-Archiv.
#  Kommentare in der config.ini bleiben erhalten.
# ============================================================
param([string]$InstallationsOrdner = '', [string]$LauncherDatei = '', [string]$UiTestRoot = '')

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$PaketStart = $InstallationsOrdner -ne ''
. (Join-Path $PSScriptRoot 'Windows-Ordner.ps1')
. (Join-Path $PSScriptRoot 'Real-ESRGAN.ps1')
. (Join-Path $PSScriptRoot 'Galerie.ps1')
. (Join-Path $PSScriptRoot 'Fortschritt.ps1')
. (Join-Path $PSScriptRoot 'Design.ps1')
$ordnerStandard = Get-BingOrdner
if ($UiTestRoot) { $ordnerStandard = @{ Daten = $UiTestRoot; Download = (Join-Path $UiTestRoot 'original'); VierK = (Join-Path $UiTestRoot '4k') } }
. (Join-Path $PSScriptRoot 'Bing-Locale.ps1')
Initialize-BingLocale (Join-Path $ordnerStandard.Daten 'ui-settings.json')
if (-not $PaketStart) { $InstallationsOrdner = $PSScriptRoot }
$RealEsrganSpeicher = Join-Path $ordnerStandard.Daten 'Real-ESRGAN'
$ConfigPfad = Join-Path $ordnerStandard.Daten 'config.ini'
$StartDatei = Join-Path $PSScriptRoot 'Bing-Archiv.ps1'

function Get-BingRealEsrgan([string]$auswahl) {
    if ($auswahl -and (Test-Path -LiteralPath $auswahl -PathType Leaf)) { return $auswahl }
    $verwaltet = Get-VerwaltetesRealEsrgan $RealEsrganSpeicher
    if ($verwaltet) { return $verwaltet }
    Find-RealEsrgan (Join-Path $InstallationsOrdner 'realesrgan')
}

# ------------------------------------------------------------
#  Hilfsfunktionen
# ------------------------------------------------------------
function Lese-Config([string]$pfad) {
    $cfg = @{}
    if (-not (Test-Path -LiteralPath $pfad)) { return $cfg }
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

# Schreibt die komplette config.ini sauber neu (mit Erklaerungen).
# Alte Zeilen, die nicht mehr gebraucht werden (z. B. Maerkte=, ArchivUrl=, Kennung=),
# fallen dabei weg. Die vorherige Datei bleibt als config.ini.bak erhalten.
function Speichere-Config($w) {
    if (Test-Path -LiteralPath $ConfigPfad) {
        Copy-Item -LiteralPath $ConfigPfad -Destination ($ConfigPfad + ".bak") -Force
    }
    $t = New-Object System.Collections.ArrayList
    $zeilen = @(
        "# ============================================================",
        "#  Bing-Archiv - Konfiguration",
        "#  Wird vom Bing-Archiv-Fenster geschrieben,",
        "#  kann aber auch von Hand bearbeitet werden.",
        "#  Format: Schluessel=Wert (Pfade ohne Anfuehrungszeichen)",
        "# ============================================================",
        "",
        "# --- Ordner ---------------------------------------------------",
        "# Hier landen die heruntergeladenen Originale",
        ("DownloadPfad=" + $w["DownloadPfad"]),
        "# Hier landen die 4K-Bilder (Originale bleiben unangetastet)",
        ("UpscalePfad=" + $w["UpscalePfad"]),
        "# Pfad zur Real-ESRGAN-Programmdatei (leer = automatisch verwalten)",
        ("RealEsrganExe=" + $w["RealEsrganExe"]),
        "# Ordner mit den Modellen (leer = Ordner models neben der exe)",
        ("ModellPfad=" + $w["ModellPfad"]),
        "",
        "# --- Laender (ja = wird heruntergeladen, nein = wird ausgelassen) ---",
        "# Die Dateien bekommen die Kennung am Ende, z. B. [US] oder [DE].",
        "# Dateien ohne Kennung zaehlen als US."
    )
    foreach ($z in $zeilen) { [void]$t.Add($z) }
    foreach ($k in $script:LandSchluessel) { [void]$t.Add(("Markt_" + $k + "=" + $w["Markt_" + $k])) }
    $rest = @(
        "",
        "# --- Ablauf ---------------------------------------------------",
        "# ja = zuerst fehlende Bilder herunterladen",
        ("Download=" + $w["Download"]),
        "# ja = zu kleine Bilder hochskalieren",
        ("Hochskalieren=" + $w["Hochskalieren"]),
        "# ja = Bild ueberspringen, wenn dasselbe Foto am selben Tag schon aus einem anderen Land da ist",
        ("DuplikatePruefen=" + $w["DuplikatePruefen"]),
        "# ja = Bilder, die schon 4K haben, in den 4K-Ordner kopieren",
        ("KopiereBereits4K=" + $w["KopiereBereits4K"]),
        "# ja = Bilder in Jahresordner einsortieren",
        ("SortiereNachJahren=" + $w["SortiereNachJahren"]),
        "",
        "# --- Qualitaet ------------------------------------------------",
        "# Zielaufloesung (4K = 3840 x 2160). Bilder darunter werden hochskaliert.",
        ("ZielBreite=" + $w["ZielBreite"]),
        ("ZielHoehe=" + $w["ZielHoehe"]),
        "# Modell = Qualitaet. Fotos: realesrgan-x4plus (weicher: realesrnet-x4plus)",
        ("Modell=" + $w["Modell"]),
        "# Ausgabeformat: jpg (klein) oder png (verlustfrei, sehr gross)",
        ("Format=" + $w["Format"]),
        "# JPG-Qualitaet von 1 bis 100",
        ("JpgQualitaet=" + $w["JpgQualitaet"]),
        "# Kachelgroesse: 0 = automatisch (bei Grafikkartenfehlern 200 oder 100)",
        ("Kachel=" + $w["Kachel"]),
        "# Zum Reparieren: loescht alle 4K-Bilder ab diesem Zeitpunkt und erzeugt sie neu.",
        "# Format: 2026-11-24 22:30. Danach wieder leeren!",
        ("NeuErzeugenAb=" + $w["NeuErzeugenAb"]),
        "",
        "# --- Geschwindigkeit ------------------------------------------",
        "# Anzahl paralleler Worker zum Hochskalieren (1 bis 3)",
        ("ParallelFenster=" + $w["ParallelFenster"])
    )
    foreach ($z in $rest) { [void]$t.Add($z) }

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $ConfigPfad))
    $temp = $ConfigPfad + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllLines($temp, [string[]]$t.ToArray(), $utf8)
        if ([IO.File]::Exists($ConfigPfad)) {
            [IO.File]::Replace($temp, $ConfigPfad, [NullString]::Value)
        }
        else { [IO.File]::Move($temp, $ConfigPfad) }
    } finally { [IO.File]::Delete($temp) }
}

function Ja-Nein($checkbox) {
    if ($checkbox.Checked) { return "ja" }
    return "nein"
}

function Setze-Zahl($feld, $wert, $standard) {
    $n = 0
    if (-not [int]::TryParse([string]$wert, [ref]$n)) { $n = $standard }
    $n = [Math]::Max([int]$feld.Minimum, [Math]::Min([int]$feld.Maximum, $n))
    $feld.Value = $n
}

function Neue-Beschriftung($eltern, [string]$text, [int]$x, [int]$y, [int]$breite) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.AutoEllipsis = $true
    $l.Location = New-Object System.Drawing.Point($x, ($y + 3))
    $l.Size = New-Object System.Drawing.Size($breite, 20)
    $eltern.Controls.Add($l)
    return $l
}

function Neue-Pfadzeile($gruppe, [string]$text, [int]$y, [string]$typ) {
    [void](Neue-Beschriftung $gruppe $text 10 $y 135)
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Location = New-Object System.Drawing.Point(150, $y)
    $tb.Size = New-Object System.Drawing.Size(365, 23)
    $gruppe.Controls.Add($tb)

    $b = New-Object System.Windows.Forms.Button
    $b.Text = (Bing-T 'Waehlen ...')
    $b.Location = New-Object System.Drawing.Point(525, ($y - 1))
    $b.Size = New-Object System.Drawing.Size(85, 25)
    $b.Add_Click({
        if ($typ -eq "datei") {
            $d = New-Object System.Windows.Forms.OpenFileDialog
            $d.Filter = ((Bing-T 'Programm (*.exe)') + "|*.exe|" + (Bing-T 'Alle Dateien') + " (*.*)|*.*")
            if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $tb.Text = $d.FileName }
        }
        else {
            $d = New-Object System.Windows.Forms.FolderBrowserDialog
            if ($tb.Text -and (Test-Path -LiteralPath $tb.Text)) { $d.SelectedPath = $tb.Text }
            if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { $tb.Text = $d.SelectedPath }
        }
    }.GetNewClosure())
    $gruppe.Controls.Add($b)
    return $tb
}

function Neues-Haekchen($eltern, [string]$text, [int]$x, [int]$y, [int]$breite) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $text
    $c.Location = New-Object System.Drawing.Point($x, $y)
    $c.Size = New-Object System.Drawing.Size($breite, 22)
    $eltern.Controls.Add($c)
    return $c
}

function Neues-Zahlenfeld($eltern, [int]$x, [int]$y, [int]$breite, [int]$min, [int]$max, [int]$schritt) {
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Location = New-Object System.Drawing.Point($x, $y)
    $n.Size = New-Object System.Drawing.Size($breite, 23)
    $n.Minimum = $min
    $n.Maximum = $max
    $n.Increment = $schritt
    $eltern.Controls.Add($n)
    return $n
}

function Neue-Gruppe($form, [string]$titel, [int]$y, [int]$hoehe) {
    $g = New-Object System.Windows.Forms.GroupBox
    $g.Text = $titel
    $g.Location = New-Object System.Drawing.Point(12, $y)
    $g.Size = New-Object System.Drawing.Size(620, $hoehe)
    $form.Controls.Add($g)
    return $g
}

# ------------------------------------------------------------
#  Fenster aufbauen
# ------------------------------------------------------------
try {
    $cfg = Lese-Config $ConfigPfad
    if (-not (Test-Path -LiteralPath $ConfigPfad)) {
        $altPfad = Join-Path $InstallationsOrdner 'config.ini'
        $cfg = Lese-Config $altPfad
        if ($PaketStart) {
            $cfg.Remove('DownloadPfad')
            $cfg.Remove('RealEsrganExe')
        }
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = (Bing-T 'Bing-Archiv - Einstellungen')
    if ($BingUiState.Language -eq 'ar') {
        $form.RightToLeft = [System.Windows.Forms.RightToLeft]::Yes
        $form.RightToLeftLayout = $true
    }
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.ShowInTaskbar = $true
    $form.ShowIcon = $true
    if ($LauncherDatei) {
        Initialize-BingTaskleiste $form $LauncherDatei
    }
    $form.MaximizeBox = $false
    $form.ClientSize = New-Object System.Drawing.Size(645, 690)
    $form.Font = New-Object System.Drawing.Font("Segoe UI", 9)

    # --- Ordner und Programm ---
    $gOrdner = Neue-Gruppe $form (Bing-T 'Ordner und Programm') 10 170
    $tbDl    = Neue-Pfadzeile $gOrdner (Bing-T 'Download-Ordner (Originale)') 25 "ordner"
    $tbUp    = Neue-Pfadzeile $gOrdner (Bing-T '4K-Ordner') 60 "ordner"
    $tbExe   = Neue-Pfadzeile $gOrdner "Real-ESRGAN (exe)" 95 "datei"
    $tbModP  = Neue-Pfadzeile $gOrdner (Bing-T 'Modell-Ordner (optional)') 130 "ordner"

    # --- Laender ---
    $gLand = Neue-Gruppe $form (Bing-T 'Laender (Haekchen = wird heruntergeladen)') 190 135
    $laender = @(
        @{ K = "US";    T = "US - USA" },
        @{ K = "DE";    T = "DE - Deutschland" },
        @{ K = "GB";    T = "GB - Grossbritannien" },
        @{ K = "CA_EN"; T = "CA - Kanada (englisch)" },
        @{ K = "CA_FR"; T = "CA - Kanada (franzoesisch)" },
        @{ K = "FR";    T = "FR - Frankreich" },
        @{ K = "ES";    T = "ES - Spanien" },
        @{ K = "IT";    T = "IT - Italien" },
        @{ K = "IN";    T = "IN - Indien" },
        @{ K = "JP";    T = "JP - Japan" },
        @{ K = "CN";    T = "CN - China" },
        @{ K = "BR";    T = "BR - Brasilien" },
        @{ K = "ROW";   T = "ROW - Rest der Welt" }
    )
    $script:LandSchluessel = @($laender | ForEach-Object { $_.K })
    $landHaken = @{}
    for ($i = 0; $i -lt $laender.Count; $i++) {
        $spalte = [Math]::Floor($i / 5)
        $zeile = $i % 5
        $c = Neues-Haekchen $gLand $laender[$i].T (15 + 200 * $spalte) (22 + 22 * $zeile) 195
        $landHaken[$laender[$i].K] = $c
    }

    # --- Ablauf ---
    $gAblauf = Neue-Gruppe $form (Bing-T 'Ablauf') 335 80
    $cbDownload = Neues-Haekchen $gAblauf (Bing-T 'Bilder herunterladen') 15 22 190
    $cbUpscale  = Neues-Haekchen $gAblauf (Bing-T 'Zu kleine Bilder hochskalieren') 215 22 200
    $cbDup      = Neues-Haekchen $gAblauf (Bing-T 'Doppelte Fotos ueberspringen') 420 22 190
    $cbKopie    = Neues-Haekchen $gAblauf (Bing-T 'Bilder, die schon 4K sind, kopieren') 15 48 250
    $cbJahre    = Neues-Haekchen $gAblauf (Bing-T 'In Jahresordner sortieren') 280 48 200

    # --- Qualitaet und Geschwindigkeit ---
    $gQual = Neue-Gruppe $form (Bing-T 'Qualitaet und Geschwindigkeit') 425 180
    [void](Neue-Beschriftung $gQual (Bing-T 'Modell (Qualitaet)') 10 25 125)
    $cbModell = New-Object System.Windows.Forms.ComboBox
    $cbModell.Location = New-Object System.Drawing.Point(140, 25)
    $cbModell.Size = New-Object System.Drawing.Size(150, 23)
    $cbModell.DropDownStyle = "DropDown"
    [void]$cbModell.Items.AddRange(@("realesrgan-x4plus", "realesrnet-x4plus", "realesrgan-x4plus-anime"))
    $gQual.Controls.Add($cbModell)

    [void](Neue-Beschriftung $gQual (Bing-T 'Format') 310 25 125)
    $cbFormat = New-Object System.Windows.Forms.ComboBox
    $cbFormat.Location = New-Object System.Drawing.Point(440, 25)
    $cbFormat.Size = New-Object System.Drawing.Size(150, 23)
    $cbFormat.DropDownStyle = "DropDownList"
    [void]$cbFormat.Items.AddRange(@("jpg", "png"))
    $gQual.Controls.Add($cbFormat)

    [void](Neue-Beschriftung $gQual (Bing-T 'Ziel-Breite (Pixel)') 10 58 125)
    $nBreite = Neues-Zahlenfeld $gQual 140 58 150 640 15360 10
    [void](Neue-Beschriftung $gQual (Bing-T 'Ziel-Hoehe (Pixel)') 310 58 125)
    $nHoehe = Neues-Zahlenfeld $gQual 440 58 150 360 8640 10

    [void](Neue-Beschriftung $gQual (Bing-T 'JPG-Qualitaet (1-100)') 10 91 125)
    $nJpg = Neues-Zahlenfeld $gQual 140 91 150 1 100 1
    [void](Neue-Beschriftung $gQual (Bing-T 'Parallele Worker (1-3)') 310 91 130)
    $nFenster = Neues-Zahlenfeld $gQual 440 91 150 1 3 1

    [void](Neue-Beschriftung $gQual (Bing-T 'Kachelgroesse (0 = auto)') 10 124 130)
    $nKachel = Neues-Zahlenfeld $gQual 140 124 150 0 2000 50
    [void](Neue-Beschriftung $gQual (Bing-T 'Neu erzeugen ab') 310 124 125)
    $tbAb = New-Object System.Windows.Forms.TextBox
    $tbAb.Location = New-Object System.Drawing.Point(440, 124)
    $tbAb.Size = New-Object System.Drawing.Size(150, 23)
    $gQual.Controls.Add($tbAb)

    $hinweis = New-Object System.Windows.Forms.Label
    $hinweis.Text = (Bing-T 'Neu erzeugen ab: nur zum Reparieren, Format 2026-11-24 22:30 (loescht alle 4K-Bilder ab dann). Danach wieder leeren!')
    $hinweis.Location = New-Object System.Drawing.Point(10, 152)
    $hinweis.Size = New-Object System.Drawing.Size(600, 25)
    $hinweis.Tag = 'BingHinweis'
    $gQual.Controls.Add($hinweis)

    # --- Knoepfe ---
    $btnSpeichern = New-Object System.Windows.Forms.Button
    $btnSpeichern.Text = (Bing-T 'Speichern')
    $btnSpeichern.Location = New-Object System.Drawing.Point(12, 625)
    $btnSpeichern.Size = New-Object System.Drawing.Size(150, 40)
    $form.Controls.Add($btnSpeichern)

    $btnStart = New-Object System.Windows.Forms.Button
    $btnStart.Text = (Bing-T 'Speichern und starten')
    $btnStart.Tag = 'BingStart'
    $btnStart.Location = New-Object System.Drawing.Point(172, 625)
    $btnStart.Size = New-Object System.Drawing.Size(200, 40)
    $btnStart.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $form.Controls.Add($btnStart)

    $btnGalerie = New-Object System.Windows.Forms.Button
    $btnGalerie.Text = (Bing-T 'Galerie')
    $btnGalerie.SetBounds(382, 625, 90, 40)
    $form.Controls.Add($btnGalerie)
    Show-BingGalerie $form $tbUp $btnGalerie

    $updateStatus = Neue-Beschriftung $form (Bing-T 'Real-ESRGAN wird geprueft ...') 12 667 620
    $updateStatus.Tag = 'BingHinweis'
    $tipp = New-Object System.Windows.Forms.ToolTip
    $tipp.SetToolTip($tbExe, 'Leeres Feld: Real-ESRGAN automatisch verwalten')

    $btnZu = New-Object System.Windows.Forms.Button
    $btnZu.Text = (Bing-T 'Schliessen')
    $btnZu.Location = New-Object System.Drawing.Point(482, 625)
    $btnZu.Size = New-Object System.Drawing.Size(150, 40)
    $btnZu.Add_Click({ $form.Close() })
    $form.Controls.Add($btnZu)

    # ------------------------------------------------------------
    #  Werte aus der config.ini ins Fenster laden
    # ------------------------------------------------------------
    $tbDl.Text   = Hole $cfg "DownloadPfad" $ordnerStandard.Download
    $tbUp.Text   = Hole $cfg "UpscalePfad" $ordnerStandard.VierK
    $tbExe.Text  = Hole $cfg "RealEsrganExe" ''
    if ($tbExe.Text -and -not (Test-Path -LiteralPath $tbExe.Text -PathType Leaf)) { $tbExe.Text = '' }
    $tbModP.Text = Hole $cfg "ModellPfad" ""

    # Alte config.ini mit "Maerkte=US,DE" weiter verstehen
    $hatNeue = $false
    foreach ($k in $landHaken.Keys) { if ($cfg.ContainsKey("Markt_" + $k)) { $hatNeue = $true } }
    $altListe = @()
    if (-not $hatNeue -and $cfg.ContainsKey("Maerkte")) {
        $altListe = @($cfg["Maerkte"] -split '[,; ]+' | ForEach-Object { $_.ToUpper() })
    }
    foreach ($k in $landHaken.Keys) {
        if ($hatNeue -or $altListe.Count -eq 0) {
            $standard = "nein"
            if ($k -eq "US") { $standard = "ja" }
            $landHaken[$k].Checked = ((Hole $cfg ("Markt_" + $k) $standard).ToLower() -eq "ja")
        }
        else {
            $landHaken[$k].Checked = ($altListe -contains $k)
        }
    }

    $cbDownload.Checked = ((Hole $cfg "Download" "ja").ToLower() -eq "ja")
    $cbUpscale.Checked  = ((Hole $cfg "Hochskalieren" "ja").ToLower() -eq "ja")
    $cbDup.Checked      = ((Hole $cfg "DuplikatePruefen" "ja").ToLower() -eq "ja")
    $cbKopie.Checked    = ((Hole $cfg "KopiereBereits4K" "ja").ToLower() -eq "ja")
    $cbJahre.Checked    = ((Hole $cfg "SortiereNachJahren" "ja").ToLower() -eq "ja")

    $cbModell.Text = Hole $cfg "Modell" "realesrgan-x4plus"
    $fmt = (Hole $cfg "Format" "jpg").ToLower()
    if ($fmt -ne "png") { $fmt = "jpg" }
    $cbFormat.SelectedItem = $fmt
    Setze-Zahl $nBreite (Hole $cfg "ZielBreite" "3840") 3840
    Setze-Zahl $nHoehe (Hole $cfg "ZielHoehe" "2160") 2160
    Setze-Zahl $nJpg (Hole $cfg "JpgQualitaet" "95") 95
    Setze-Zahl $nFenster (Hole $cfg "ParallelFenster" "2") 2
    Setze-Zahl $nKachel (Hole $cfg "Kachel" "0") 0
    $tbAb.Text = Hole $cfg "NeuErzeugenAb" ""

    # ------------------------------------------------------------
    #  Speichern
    # ------------------------------------------------------------
    $speichern = {
        if ($tbDl.Text.Trim() -eq "" -or $tbUp.Text.Trim() -eq "") {
            [System.Windows.Forms.MessageBox]::Show((Bing-T 'Bitte Download-Ordner und 4K-Ordner angeben.'), "Bing-Archiv", "OK", "Warning") | Out-Null
            return $false
        }
        if ($tbDl.Text.Trim().TrimEnd("\") -eq $tbUp.Text.Trim().TrimEnd("\")) {
            [System.Windows.Forms.MessageBox]::Show((Bing-T 'Download-Ordner und 4K-Ordner muessen verschieden sein, sonst werden Originale und 4K-Bilder vermischt.'), "Bing-Archiv", "OK", "Warning") | Out-Null
            return $false
        }
        $ab = $tbAb.Text.Trim()
        if ($ab -ne "" -and $ab -notmatch '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$') {
            [System.Windows.Forms.MessageBox]::Show((Bing-T 'Bei ''Neu erzeugen ab'' bitte das Format 2026-11-24 22:30 verwenden oder das Feld leeren.'), "Bing-Archiv", "OK", "Warning") | Out-Null
            return $false
        }
        $keinLand = $true
        foreach ($k in $landHaken.Keys) { if ($landHaken[$k].Checked) { $keinLand = $false } }
        if ($cbDownload.Checked -and $keinLand) {
            [System.Windows.Forms.MessageBox]::Show((Bing-T 'Download ist eingeschaltet, aber kein Land ausgewaehlt. Bitte mindestens ein Land ankreuzen.'), "Bing-Archiv", "OK", "Warning") | Out-Null
            return $false
        }
        $werte = [ordered]@{}
        $werte["DownloadPfad"]  = $tbDl.Text.Trim()
        $werte["UpscalePfad"]   = $tbUp.Text.Trim()
        $werte["RealEsrganExe"] = $tbExe.Text.Trim()
        $werte["ModellPfad"]    = $tbModP.Text.Trim()
        foreach ($l in $laender) { $werte["Markt_" + $l.K] = Ja-Nein $landHaken[$l.K] }
        $werte["Download"]           = Ja-Nein $cbDownload
        $werte["Hochskalieren"]      = Ja-Nein $cbUpscale
        $werte["DuplikatePruefen"]   = Ja-Nein $cbDup
        $werte["KopiereBereits4K"]   = Ja-Nein $cbKopie
        $werte["SortiereNachJahren"] = Ja-Nein $cbJahre
        $werte["Modell"]          = $cbModell.Text.Trim()
        $werte["Format"]          = [string]$cbFormat.SelectedItem
        $werte["ZielBreite"]      = [string][int]$nBreite.Value
        $werte["ZielHoehe"]       = [string][int]$nHoehe.Value
        $werte["JpgQualitaet"]    = [string][int]$nJpg.Value
        $werte["ParallelFenster"] = [string][int]$nFenster.Value
        $werte["Kachel"]          = [string][int]$nKachel.Value
        $werte["NeuErzeugenAb"]   = $ab

        Speichere-Config $werte
        return $true
    }

    $btnSpeichern.Add_Click({
        try {
            if (& $speichern) {
                [System.Windows.Forms.MessageBox]::Show((Bing-T 'Einstellungen gespeichert.'), "Bing-Archiv", "OK", "Information") | Out-Null
            }
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show(((Bing-T 'Fehler') + " (" + (Bing-T 'Speichern') + "):" + [Environment]::NewLine + $_.Exception.Message), "Bing-Archiv", "OK", "Error") | Out-Null
        }
    })

    $btnStart.Add_Click({
        try {
            if (& $speichern) {
                $exe = Get-BingRealEsrgan $tbExe.Text.Trim()
                if ($cbUpscale.Checked -and -not $exe) {
                    [System.Windows.Forms.MessageBox]::Show(
                        'Real-ESRGAN fehlt noch. Warte auf die Installation oder starte nur den Download.',
                        'Bing-Archiv', 'OK', 'Warning') | Out-Null
                    return
                }
                $argumente = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
                    '-File', ('"{0}"' -f $StartDatei), '-Konfigurationsdatei', ('"{0}"' -f $ConfigPfad), '-Fensterlos')
                if ($exe) { $argumente += @('-Upscaler', ('"{0}"' -f $exe)) }
                Show-BingFortschritt $form $argumente $PSScriptRoot $designZustand.Farben
            }
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show(((Bing-T 'Fehler') + ":" + [Environment]::NewLine + $_.Exception.Message), "Bing-Archiv", "OK", "Error") | Out-Null
        }
    })

    $update = [PowerShell]::Create()
    [void]$update.AddScript({
        param($skript, $speicher)
        . $skript
        Update-RealEsrgan $speicher
    }.ToString()).AddArgument((Join-Path $PSScriptRoot 'Real-ESRGAN.ps1')).AddArgument($RealEsrganSpeicher)
    $vorgang = $null
    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 250
    $form.Add_Shown({
        $script:vorgang = $update.BeginInvoke()
        $timer.Start()
    })
    $timer.Add_Tick({
        if (-not $vorgang.IsCompleted) { return }
        $timer.Stop()
        try {
            [void]$update.EndInvoke($vorgang)
            $updateStatus.Text = (Bing-T 'Real-ESRGAN ist bereit. Offizielles Windows-Paket geprueft.')
        } catch {
            if (Get-BingRealEsrgan $tbExe.Text.Trim()) {
                $updateStatus.Text = (Bing-T 'Update nicht erreichbar. Vorhandenes Real-ESRGAN bleibt nutzbar.')
            } else {
                $updateStatus.Text = (Bing-T 'Real-ESRGAN fehlt: ') + $_.Exception.GetBaseException().Message
            }
        }
    })
    $designZustand = Initialize-BingDesign $form (Join-Path $ordnerStandard.Daten 'design.json')
    if ($UiTestRoot) {
        try {
            [pscustomobject]@{ Title = $form.Text; Mode = [string]$form.RightToLeft; Count = $form.Controls.Count }
            return
        } finally { $timer.Dispose(); $update.Dispose(); $tipp.Dispose(); $form.Dispose() }
    }
    try { [void]$form.ShowDialog() }
    finally {
        $timer.Dispose()
        $update.Dispose()
        $tipp.Dispose()
    }
}
catch {
    if ($UiTestRoot) { throw }
    [System.Windows.Forms.MessageBox]::Show("Das Fenster konnte nicht gestartet werden:`n" + $_.Exception.Message, "Bing-Archiv", "OK", "Error") | Out-Null
}
