function Format-BingBildDateigroesse([long]$bytes) {
    if ($bytes -ge 1GB) { return '{0:N2} GiB ({1:N0} Byte)' -f ($bytes / 1GB), $bytes }
    if ($bytes -ge 1MB) { return '{0:N2} MiB ({1:N0} Byte)' -f ($bytes / 1MB), $bytes }
    if ($bytes -ge 1KB) { return '{0:N2} KiB ({1:N0} Byte)' -f ($bytes / 1KB), $bytes }
    return '{0:N0} Byte' -f $bytes
}

function Get-BingBildMetadaten([Drawing.Image]$bild) {
    $werte = @{}
    foreach ($eintrag in $bild.PropertyItems) { $werte[$eintrag.Id] = $eintrag }

    $textfelder = [ordered]@{
        'Aufnahmedatum' = 0x9003
        'Beschreibung' = 0x010E
        'Autor' = 0x013B
        'Copyright' = 0x8298
        'Kamerahersteller' = 0x010F
        'Kameramodell' = 0x0110
        'Software' = 0x0131
    }
    foreach ($name in $textfelder.Keys) {
        $eintrag = $werte[$textfelder[$name]]
        if ($eintrag.Type -ne 2 -or -not $eintrag.Value.Length) { continue }
        $text = [Text.Encoding]::ASCII.GetString($eintrag.Value).Trim([char]0).Trim()
        if ($text) { '{0}: {1}' -f $name, $text }
    }

    $iso = $werte[0x8827]
    if ($iso.Type -eq 3 -and $iso.Value.Length -ge 2) {
        'ISO: {0}' -f [BitConverter]::ToUInt16($iso.Value, 0)
    }
    $messwerte = [ordered]@{
        0x829A = 'Belichtungszeit: {0:0.######} s'
        0x829D = 'Blende: f/{0:0.##}'
        0x920A = 'Brennweite: {0:0.##} mm'
    }
    foreach ($feld in $messwerte.GetEnumerator()) {
        $eintrag = $werte[$feld.Key]
        if ($eintrag.Type -ne 5 -or $eintrag.Value.Length -lt 8) { continue }
        $nenner = [BitConverter]::ToUInt32($eintrag.Value, 4)
        if ($nenner) { $feld.Value -f ([BitConverter]::ToUInt32($eintrag.Value, 0) / $nenner) }
    }
}

function Show-BingGalerie($form, $pfadFeld, $button) {
    $bereich = New-Object Windows.Forms.GroupBox
    $bereich.Text = (Bing-T '4K-Galerie')
    $bereich.Location = New-Object Drawing.Point(645, 10)
    $bereich.Size = New-Object Drawing.Size(540, 655)
    $bereich.Visible = $false
    $form.Controls.Add($bereich)

    $ordner = New-Object Windows.Forms.TreeView
    $ordner.SetBounds(10, 22, 202, 620)
    $ordner.HideSelection = $false
    $bereich.Controls.Add($ordner)

    $dateien = New-Object Windows.Forms.ListBox
    $dateien.SetBounds(222, 22, 307, 124)
    $dateien.DisplayMember = 'Name'
    $dateien.HorizontalScrollbar = $true
    $bereich.Controls.Add($dateien)

    $info = New-Object Windows.Forms.TextBox
    $info.SetBounds(222, 154, 307, 120)
    $info.Multiline = $true
    $info.ReadOnly = $true
    $info.ScrollBars = 'Vertical'
    $bereich.Controls.Add($info)

    $bild = New-Object Windows.Forms.PictureBox
    $bild.SetBounds(222, 282, 307, 358)
    $bild.SizeMode = 'Zoom'
    $bereich.Controls.Add($bild)

    $ordner.Add_BeforeExpand({
        param($sender, $eventArgs)
        $knoten = $eventArgs.Node
        if ($knoten.Nodes.Count -ne 1 -or $knoten.Nodes[0].Tag) { return }
        $knoten.Nodes.Clear()
        try {
            foreach ($kind in (Get-ChildItem -LiteralPath $knoten.Tag -Directory -ErrorAction Stop | Sort-Object Name)) {
                if ($kind.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                $neu = $knoten.Nodes.Add($kind.Name)
                $neu.Tag = $kind.FullName
                [void]$neu.Nodes.Add('')
            }
        } catch { $info.Text = (Bing-T 'Ordner konnte nicht gelesen werden.') }
    }.GetNewClosure())

    $ordner.Add_AfterSelect({
        param($sender, $eventArgs)
        $dateien.ClearSelected()
        $dateien.Items.Clear()
        if (-not $eventArgs.Node.Tag) { return }
        try {
            foreach ($datei in (Get-ChildItem -LiteralPath $eventArgs.Node.Tag -File -ErrorAction Stop |
                Where-Object Extension -Match '^\.(jpg|jpeg|png|bmp|gif|tiff?)$' | Sort-Object Name)) {
                [void]$dateien.Items.Add($datei)
            }
            $info.Text = "$($dateien.Items.Count) Bilder"
            if ($dateien.Items.Count) { $dateien.SelectedIndex = 0 }
        } catch { $info.Text = (Bing-T 'Bilder konnten nicht aufgelistet werden.') }
    }.GetNewClosure())

    $dateien.Add_SelectedIndexChanged({
        $vorher = $bild.Image
        $bild.Image = $null
        if ($vorher) { $vorher.Dispose() }
        $datei = $dateien.SelectedItem
        if (-not $datei) { $info.Clear(); return }
        try {
            $datei.Refresh()
            $groesse = Format-BingBildDateigroesse $datei.Length
            $original = [Drawing.Image]::FromFile($datei.FullName)
            try {
                $bild.Image = New-Object Drawing.Bitmap($original)
                $zeilen = @(
                    "$($original.Width) x $($original.Height) Pixel"
                    "Dateigroesse: $groesse"
                    "Dateiformat: $($datei.Extension.TrimStart('.').ToUpperInvariant())"
                    Get-BingBildMetadaten $original
                )
                $info.Lines = [string[]]$zeilen
            } finally { $original.Dispose() }
        } catch { $info.Text = (Bing-T 'Vorschau konnte nicht geladen werden.') }
    }.GetNewClosure())

    $laden = {
        $dateien.ClearSelected()
        $dateien.Items.Clear()
        $ordner.Nodes.Clear()
        $pfad = $pfadFeld.Text.Trim()
        if (-not $pfad -or -not (Test-Path -LiteralPath $pfad -PathType Container)) {
            $info.Text = (Bing-T 'Der eingestellte 4K-Ordner ist noch nicht vorhanden.')
            return
        }
        $wurzel = $ordner.Nodes.Add('4K-Ordner')
        $wurzel.Tag = $pfad
        [void]$wurzel.Nodes.Add('')
        $wurzel.Expand()
        $ordner.SelectedNode = $wurzel
    }.GetNewClosure()

    $button.Add_Click({
        $offen = -not $bereich.Visible
        $bereich.Visible = $offen
        if ($offen) {
            $form.ClientSize = New-Object Drawing.Size(1197, $form.ClientSize.Height)
            $button.Text = (Bing-T 'Galerie zu')
            & $laden
        } else {
            $form.ClientSize = New-Object Drawing.Size(645, $form.ClientSize.Height)
            $button.Text = (Bing-T 'Galerie')
            $dateien.ClearSelected()
            $dateien.Items.Clear()
        }
    }.GetNewClosure())
    $pfadFeld.Add_Leave({ if ($bereich.Visible) { & $laden } }.GetNewClosure())
    $form.Add_FormClosed({ if ($bild.Image) { $bild.Image.Dispose() } }.GetNewClosure())
}
