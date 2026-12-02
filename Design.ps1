$BingDesigns = [ordered]@{
    Dunkel = @{
        background='#10151e'; surface='#18212e'; raised='#243143'; line='#526179'
        primary='#2563eb'; text='#f1f5f9'; muted='#bac7d8'; focus='#fbbf24'; error='#fda4af'
    }
    Hell = @{
        background='#e8eff5'; surface='#f9fbfd'; text='#17283a'; muted='#40586e'; line='#aab9c5'; raised='#e5eef7'
    }
    Kontrast = @{
        background='#090717'; surface='#16122a'; text='#fff9eb'; muted='#e3d8fb'; line='#8873b3'; raised='#271f40'
    }
    GTA = @{
        background='#160f27'; surface='#271937'; text='#fff0fb'; muted='#e8bddc'; line='#845486'
        raised='#3a2450'; primary='#bf347e'; focus='#7ff5dc'
    }
    Minecraft = @{
        background='#181e15'; surface='#263822'; text='#f3f5de'; muted='#c3d5a5'; line='#69825a'
        raised='#3c4930'; primary='#4b732d'; focus='#f4e090'
    }
    Diablo = @{
        background='#170f0e'; surface='#2a1b18'; text='#f6e8cd'; muted='#d3b89f'; line='#795044'
        raised='#3a2520'; primary='#9c3228'; focus='#f4bd6f'
    }
}

function ConvertTo-BingDesign($daten) {
    $farben = @{}
    foreach ($eintrag in $daten.PSObject.Properties) {
        if (-not $BingDesigns.Dunkel.ContainsKey($eintrag.Name)) { continue }
        if ($eintrag.Value -isnot [string] -or $eintrag.Value -notmatch '^#[a-fA-F0-9]{6}$') {
            throw 'Die Farben muessen im Format #RRGGBB angegeben sein.'
        }
        $farben[$eintrag.Name] = $eintrag.Value
    }
    if (-not $farben.Count) { throw 'Die JSON-Datei enthaelt keine Designfarben.' }
    return $farben
}

function Get-BingDesignFarben([string]$name, $eigeneFarben) {
    $palette = $BingDesigns.Dunkel.Clone()
    $auswahl = if ($name -eq 'Eigenes Design') { $eigeneFarben } else { $BingDesigns[$name] }
    foreach ($key in $auswahl.Keys) { $palette[$key] = $auswahl[$key] }
    $farben = @{}
    foreach ($key in $palette.Keys) { $farben[$key] = [Drawing.ColorTranslator]::FromHtml($palette[$key]) }
    return $farben
}

function Import-BingFensterStil {
    if (-not ('BingFensterStil' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'Fenster-Stil.cs')
    }
}

function Initialize-BingTaskleiste($form, [string]$launcher) {
    Import-BingFensterStil
    $form.Add_HandleCreated({
        param($sender, $ereignis)
        [BingFensterStil]::SetTaskbarIdentity($sender.Handle, $launcher)
    }.GetNewClosure())
    $form.Add_FormClosed({
        param($sender, $ereignis)
        if ($sender.IsHandleCreated) { [BingFensterStil]::SetTaskbarIdentity($sender.Handle, $null) }
    })
}

function Set-BingFensterStil($form, $farben) {
    if (-not $script:BingFensterIcon) {
        $script:BingFensterIcon = New-Object Drawing.Icon((Join-Path $PSScriptRoot 'Bing-Archiv.ico'))
    }
    $form.Icon = $script:BingFensterIcon
    Import-BingFensterStil
    if (-not [Windows.Forms.SystemInformation]::HighContrast) {
        $dunkel = $farben.background.GetBrightness() -lt 0.5
        $hintergrund = [Drawing.ColorTranslator]::ToWin32($farben.background)
        $schrift = [Drawing.ColorTranslator]::ToWin32($farben.text)
        [BingFensterStil]::SetTitleBar($form.Handle, $dunkel, $hintergrund, $schrift)
    }
}

function Set-BingDesign($element, $farben) {
    $element.ForeColor = $farben.text
    if ($element -is [Windows.Forms.Form]) {
        $element.BackColor = $farben.background
        Set-BingFensterStil $element $farben
    } elseif ($element -is [Windows.Forms.PictureBox]) {
        $element.BackColor = $farben.background
    } elseif ($element -is [Windows.Forms.Button]) {
        $element.UseVisualStyleBackColor = $false
        $element.FlatStyle = 'Flat'
        $element.BackColor = $farben.raised
        $element.FlatAppearance.BorderColor = $farben.line
        $element.FlatAppearance.MouseOverBackColor = $farben.surface
        $element.FlatAppearance.MouseDownBackColor = $farben.background
        if ($element.Tag -eq 'BingStart') { $element.FlatAppearance.BorderColor = $farben.primary }
    } elseif ($element -is [Windows.Forms.TextBoxBase] -or $element -is [Windows.Forms.ComboBox] -or
        $element -is [Windows.Forms.NumericUpDown] -or $element -is [Windows.Forms.ListBox]) {
        $element.BackColor = $farben.raised
    } elseif ($element -is [Windows.Forms.TreeView]) {
        $element.BackColor = $farben.background
        $element.LineColor = $farben.line
    } elseif ($element -is [Windows.Forms.MenuStrip]) {
        $element.BackColor = $farben.surface
        foreach ($menu in $element.Items) {
            $menu.BackColor = $farben.surface
            $menu.ForeColor = $farben.text
            $menu.DropDown.BackColor = $farben.surface
            foreach ($eintrag in $menu.DropDownItems) {
                $eintrag.BackColor = $farben.surface
                $eintrag.ForeColor = $farben.text
            }
        }
    } else {
        $element.BackColor = $farben.surface
    }
    if ($element.Tag -eq 'BingHinweis') { $element.ForeColor = $farben.muted }
    foreach ($kind in $element.Controls) { Set-BingDesign $kind $farben }
}

function Initialize-BingDesign($form, [string]$pfad) {
    $zustand = @{ Name = 'Dunkel'; EigeneFarben = $null; Farben = $null }
    if (Test-Path -LiteralPath $pfad -PathType Leaf) {
        try {
            $daten = Get-Content -LiteralPath $pfad -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($daten.Name -eq 'Eigenes Design') {
                $zustand.EigeneFarben = ConvertTo-BingDesign $daten.EigeneFarben
                $zustand.Name = 'Eigenes Design'
            } elseif ($daten.Name -is [string] -and $BingDesigns.Contains($daten.Name)) {
                $zustand.Name = $daten.Name
            }
        } catch { $zustand.Name = 'Dunkel' }
    }

    $menu = New-Object Windows.Forms.MenuStrip
    $design = New-Object Windows.Forms.ToolStripMenuItem('Design')
    [void]$menu.Items.Add($design)
    foreach ($element in $form.Controls) { $element.Top += $menu.Height }
    $form.ClientSize = New-Object Drawing.Size($form.ClientSize.Width, ($form.ClientSize.Height + $menu.Height))
    $form.Controls.Add($menu)
    $form.MainMenuStrip = $menu

    $waehlen = {
        param([string]$name, $eigeneFarben)
        $farben = Get-BingDesignFarben $name $eigeneFarben
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $pfad))
        @{ Name = $name; EigeneFarben = $eigeneFarben } | ConvertTo-Json |
            Set-Content -LiteralPath $pfad -Encoding UTF8
        $zustand.Name = $name
        $zustand.EigeneFarben = $eigeneFarben
        $zustand.Farben = $farben
        foreach ($eintrag in $design.DropDownItems) {
            if ($eintrag.Tag) { $eintrag.Checked = $eintrag.Tag -eq $name }
        }
        Set-BingDesign $form $farben
    }.GetNewClosure()

    foreach ($name in $BingDesigns.Keys) {
        $eintrag = $design.DropDownItems.Add($name)
        $eintrag.Tag = $name
        $eintrag.Checked = $zustand.Name -eq $name
        $eintrag.Add_Click({
            param($sender, $ereignis)
            try { & $waehlen $sender.Tag $zustand.EigeneFarben }
            catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design') }
        }.GetNewClosure())
    }
    $eigene = $design.DropDownItems.Add('Eigenes Design')
    $eigene.Tag = 'Eigenes Design'
    $eigene.Checked = $zustand.Name -eq $eigene.Tag
    $eigene.Visible = $null -ne $zustand.EigeneFarben
    $eigene.Add_Click({
        try { & $waehlen 'Eigenes Design' $zustand.EigeneFarben }
        catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design') }
    }.GetNewClosure())
    [void]$design.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    $laden = $design.DropDownItems.Add('Design-JSON laden ...')
    $laden.Add_Click({
        $dialog = New-Object Windows.Forms.OpenFileDialog
        $dialog.Filter = 'Design (JSON)|*.json'
        try {
            if ($dialog.ShowDialog($form) -eq 'OK') {
                $daten = Get-Content -LiteralPath $dialog.FileName -Raw -Encoding UTF8 | ConvertFrom-Json
                & $waehlen 'Eigenes Design' (ConvertTo-BingDesign $daten)
                $eigene.Visible = $true
            }
        } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design konnte nicht geladen werden') }
        finally { $dialog.Dispose() }
    }.GetNewClosure())
    $export = $design.DropDownItems.Add('Design-Beispieldatei speichern ...')
    $vorlage = $BingDesigns.Dunkel
    $export.Add_Click({
        $dialog = New-Object Windows.Forms.SaveFileDialog
        $dialog.Filter = 'Design (JSON)|*.json'
        $dialog.FileName = 'bing-design.json'
        try {
            if ($dialog.ShowDialog($form) -eq 'OK') {
                $vorlage | ConvertTo-Json | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8
            }
        } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design konnte nicht gespeichert werden') }
        finally { $dialog.Dispose() }
    }.GetNewClosure())

    $zustand.Farben = Get-BingDesignFarben $zustand.Name $zustand.EigeneFarben
    Set-BingDesign $form $zustand.Farben
    return $zustand
}
