$global:BingStandardThemes = @{}
$global:BingBasisFarben = @('background', 'surface', 'raised', 'line', 'primary', 'text', 'muted', 'focus', 'error')
$global:BingZusatzFarben = @('onPrimary', 'statusBar', 'onStatusBar', 'navigationBar', 'onNavigationBar')
$global:BingDesigns = [ordered]@{
    Dunkel = $null
    Hell = $null
}

function global:ConvertTo-BingDesign($daten) {
    $farben = @{}
    foreach ($eintrag in $daten.PSObject.Properties) {
        if ($eintrag.Name -notin ($global:BingBasisFarben + $global:BingZusatzFarben)) { continue }
        if ($eintrag.Value -isnot [string] -or $eintrag.Value -notmatch '^#[a-fA-F0-9]{6}$') {
            throw 'Die Farben muessen im Format #RRGGBB angegeben sein.'
        }
        $farben[$eintrag.Name] = $eintrag.Value
    }
    if (-not $farben.Count) { throw 'Die JSON-Datei enthaelt keine Designfarben.' }
    return $farben
}

function global:Get-BingDesignFarben([string]$name, $eigeneFarben) {
    $palette = $global:BingDesigns.Dunkel.Clone()
    $auswahl = if ($name -eq 'Eigenes Design') { $eigeneFarben } else { $global:BingDesigns[$name] }
    foreach ($key in $auswahl.Keys) { $palette[$key] = $auswahl[$key] }
    if (-not $auswahl -or -not $auswahl.ContainsKey('statusBar')) { $palette.statusBar = $palette.surface }
    if (-not $auswahl -or -not $auswahl.ContainsKey('onStatusBar')) { $palette.onStatusBar = $palette.text }
    if (-not $auswahl -or -not $auswahl.ContainsKey('navigationBar')) { $palette.navigationBar = $palette.surface }
    if (-not $auswahl -or -not $auswahl.ContainsKey('onNavigationBar')) { $palette.onNavigationBar = $palette.text }
    $farben = @{}
    foreach ($key in $palette.Keys) { $farben[$key] = [Drawing.ColorTranslator]::FromHtml($palette[$key]) }
    return $farben
}

function global:Get-BingSystemPalette {
    $pfad = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if ((Get-ItemPropertyValue -Path $pfad -Name AppsUseLightTheme -ErrorAction SilentlyContinue) -eq 0) {
        return 'dark'
    }
    return 'light'
}

function global:Read-BingTheme($daten) {
    if (($daten.version -isnot [int] -and $daten.version -isnot [long]) -or $daten.version -ne 1) {
        throw 'Diese Theme-Version wird nicht unterstuetzt.'
    }
    if ($daten.mode -isnot [string] -or $daten.mode -cnotin @('light', 'dark', 'system')) {
        throw 'Der Theme-Modus ist ungueltig.'
    }
    $schluessel = $global:BingBasisFarben + $global:BingZusatzFarben
    foreach ($modus in @('light', 'dark')) {
        foreach ($farbe in $schluessel) {
            $wert = $daten.palettes.$modus.$farbe
            if ($wert -isnot [string] -or $wert -notmatch '^#[a-fA-F0-9]{6}$') {
                throw "Die Farbe '$farbe' in '$modus' fehlt oder ist ungueltig."
            }
        }
        if ($daten.gradients -and $daten.gradients.PSObject.Properties[$modus]) {
            $gradient = $daten.gradients.$modus
            if (($gradient.angle -isnot [int] -and $gradient.angle -isnot [long]) -or
                $gradient.angle -lt 0 -or $gradient.angle -ge 360 -or $gradient.stops -isnot [array] -or
                $gradient.stops.Count -lt 2 -or $gradient.stops.Count -gt 5) { throw 'Der Verlauf ist ungueltig.' }
            $previous = -1
            foreach ($stop in $gradient.stops) {
                if (($stop.at -isnot [int] -and $stop.at -isnot [long]) -or $stop.at -le $previous -or
                    $stop.at -gt 100 -or $stop.color -isnot [string] -or $stop.color -notmatch '^#[a-fA-F0-9]{6}$') {
                    throw 'Ein Verlaufsstopp ist ungueltig.'
                }
                $previous = $stop.at
            }
            if ($gradient.stops[0].at -ne 0 -or $previous -ne 100) { throw 'Der Verlauf beginnt bei 0 und endet bei 100.' }
        }
    }
    return $daten
}

function global:Read-BingThemeFile([string]$path) {
    if ((Get-Item -LiteralPath $path -ErrorAction Stop).Length -gt 64KB) {
        throw 'Die Datei darf maximal 64 KB gross sein.'
    }
    $value = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    $name = [IO.Path]::GetFileNameWithoutExtension($path)
    if ($value.PSObject.Properties['version']) {
        $theme = Read-BingTheme $value
        $colors = ConvertTo-BingDesign $theme.palettes.((Get-BingThemePalette $theme))
        if ($theme.name -is [string] -and $theme.name.Trim()) { $name = $theme.name.Trim() }
    } else {
        $theme = $null
        $colors = ConvertTo-BingDesign $value
    }
    return @{ Name = $name.Substring(0, [Math]::Min(60, $name.Length)); Farben = $colors; Theme = $theme }
}

function global:Set-BingHeaderGradient($menu, $gradient) {
    $previous = $menu.BackgroundImage
    $menu.BackgroundImage = $null
    if ($previous) { $previous.Dispose() }
    if (-not $gradient -or $menu.Width -lt 2 -or $menu.Height -lt 2) { return }
    $image = New-Object Drawing.Bitmap($menu.Width, $menu.Height)
    $area = New-Object Drawing.Rectangle(0, 0, $image.Width, $image.Height)
    $brush = New-Object Drawing.Drawing2D.LinearGradientBrush($area, [Drawing.Color]::Black,
        [Drawing.Color]::White, [single]($gradient.angle - 90))
    $graphics = [Drawing.Graphics]::FromImage($image)
    try {
        $blend = New-Object Drawing.Drawing2D.ColorBlend
        $blend.Colors = [Drawing.Color[]]@($gradient.stops | ForEach-Object { [Drawing.ColorTranslator]::FromHtml($_.color) })
        $blend.Positions = [single[]]@($gradient.stops | ForEach-Object { $_.at / 100 })
        $brush.InterpolationColors = $blend
        $graphics.FillRectangle($brush, $area)
        $menu.BackgroundImageLayout = [Windows.Forms.ImageLayout]::Stretch
        $menu.BackgroundImage = $image
    } finally { $graphics.Dispose(); $brush.Dispose() }
}

function global:Get-BingThemePalette($theme) {
    if ($theme.mode -eq 'system') { return (Get-BingSystemPalette) }
    return $theme.mode
}

function global:Save-BingDesign($pfad, $daten) {
    $ordner = Split-Path -Parent $pfad
    [void][IO.Directory]::CreateDirectory($ordner)
    $zwischen = Join-Path $ordner ([IO.Path]::GetRandomFileName())
    try {
        $daten | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $zwischen -Encoding UTF8 -ErrorAction Stop
        if ([IO.File]::Exists($pfad)) {
            [IO.File]::Replace($zwischen, $pfad, [NullString]::Value)
        } else {
            [IO.File]::Move($zwischen, $pfad)
        }
    } finally {
        if ([IO.File]::Exists($zwischen)) { [IO.File]::Delete($zwischen) }
    }
}

function global:Import-BingFensterStil {
    if (-not ('BingFensterStil' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'Fenster-Stil.cs')
    }
}

function global:Initialize-BingTaskleiste($form, [string]$launcher) {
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

function global:Set-BingFensterStil($form, $farben) {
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

function global:Set-BingDesignDropdown($menu, $farben) {
    $menu.DropDown.BackColor = $farben.surface
    foreach ($eintrag in $menu.DropDownItems) {
        $eintrag.BackColor = $farben.surface
        $eintrag.ForeColor = $farben.text
        if ($eintrag -is [Windows.Forms.ToolStripMenuItem] -and $eintrag.HasDropDownItems) {
            Set-BingDesignDropdown $eintrag $farben
        }
    }
}

function global:Set-BingDesign($element, $farben) {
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
        if ($element.Tag -eq 'BingStart') {
            $element.BackColor = $farben.primary
            $element.ForeColor = $farben.onPrimary
            $element.FlatAppearance.BorderColor = $farben.primary
            $element.FlatAppearance.MouseOverBackColor = $farben.primary
            $element.FlatAppearance.MouseDownBackColor = $farben.primary
        }
    } elseif ($element -is [Windows.Forms.TextBoxBase] -or $element -is [Windows.Forms.ComboBox] -or
        $element -is [Windows.Forms.NumericUpDown] -or $element -is [Windows.Forms.ListBox]) {
        $element.BackColor = $farben.raised
    } elseif ($element -is [Windows.Forms.TreeView]) {
        $element.BackColor = $farben.background
        $element.LineColor = $farben.line
    } elseif ($element -is [Windows.Forms.MenuStrip]) {
        $element.BackColor = $farben.navigationBar
        foreach ($menu in $element.Items) {
            $menu.BackColor = $farben.navigationBar
            $menu.ForeColor = $farben.onNavigationBar
            Set-BingDesignDropdown $menu $farben
        }
    } else {
        $element.BackColor = $farben.surface
    }
    if ($element.Tag -eq 'BingHinweis') { $element.ForeColor = $farben.muted }
    if ($element.Tag -eq 'BingStatus') {
        $element.BackColor = $farben.statusBar
        $element.ForeColor = $farben.onStatusBar
    }
    foreach ($kind in $element.Controls) { Set-BingDesign $kind $farben }
}

function global:Update-BingThemeManager($dialog) {
    $context = $dialog.Tag
    $state = $context.State
    $list = $context.List
    foreach ($row in @($list.Controls)) { $row.Dispose() }
    for ($index = 0; $index -lt $state.Sammlung.Count; $index++) {
        $row = New-Object Windows.Forms.Panel
        $row.Size = New-Object Drawing.Size(370, 34)
        $choose = New-Object Windows.Forms.Button
        $choose.Dock = 'Fill'
        $choose.Text = $state.Sammlung[$index].Name
        $choose.Tag = $index
        $remove = New-Object Windows.Forms.Button
        $remove.Text = [string][char]0xD7
        $remove.AccessibleName = $choose.Text + ' entfernen'
        $remove.Width = 36
        $remove.Dock = 'Right'
        $remove.Tag = $index
        $choose.Add_Click({
            param($sender, $eventArgs)
            $view = $sender.FindForm()
            $context = $view.Tag
            $state = $context.State
            try {
                $entry = $state.Sammlung[[int]$sender.Tag]
                $palette = if ($entry.Theme) {
                    $entry.Theme.palettes.((Get-BingThemePalette $entry.Theme))
                } else { [pscustomobject]$entry.Farben }
                & $context.Apply 'Eigenes Design' (ConvertTo-BingDesign $palette) $entry.Theme $state.Sammlung $sender.Tag
                $view.Close()
            } catch { [void][Windows.Forms.MessageBox]::Show($view, $_.Exception.Message, 'Design') }
        })
        $remove.Add_Click({
            param($sender, $eventArgs)
            $view = $sender.FindForm()
            $context = $view.Tag
            $state = $context.State
            try {
                $id = [int]$sender.Tag
                $remaining = @(for ($i = 0; $i -lt $state.Sammlung.Count; $i++) {
                    if ($i -ne $id) { $state.Sammlung[$i] }
                })
                $index = $state.Auswahl
                if ($id -lt $index) { $index-- }
                $index = [Math]::Min($index, $remaining.Count - 1)
                $mode = $state.Name
                $theme = $null
                $colors = $null
                if ($index -ge 0) {
                    $entry = $remaining[$index]
                    $theme = $entry.Theme
                    $colors = ConvertTo-BingDesign ([pscustomobject]$entry.Farben)
                } elseif ($mode -eq 'Eigenes Design') { $mode = 'System' }
                & $context.Apply $mode $colors $theme $remaining $index $state.KatalogId $state.KatalogModus
                $context.OwnItem.Visible = $remaining.Count -gt 0
                Update-BingThemeManager $view
            } catch { [void][Windows.Forms.MessageBox]::Show($view, $_.Exception.Message, 'Design') }
        })
        $row.Controls.Add($choose)
        $row.Controls.Add($remove)
        $list.Controls.Add($row)
    }
    Set-BingDesign $dialog $state.Farben
}

function global:Show-BingThemeManager($parent, $state, $apply, $ownItem, $load) {
    $dialog = New-Object Windows.Forms.Form
    $dialog.Text = (Bing-T 'Themes verwalten')
    $dialog.ClientSize = New-Object Drawing.Size(410, 340)
    $dialog.StartPosition = 'CenterParent'
    $dialog.ShowInTaskbar = $false
    $list = New-Object Windows.Forms.FlowLayoutPanel
    $list.Dock = 'Fill'
    $list.FlowDirection = 'TopDown'
    $list.WrapContents = $false
    $list.AutoScroll = $true
    $add = New-Object Windows.Forms.Button
    $add.Text = (Bing-T 'Design-JSON laden ...')
    $add.Dock = 'Bottom'
    $add.Height = 36
    $dialog.Controls.Add($list)
    $dialog.Controls.Add($add)
    $dialog.Tag = @{ State=$state; Apply=$apply; OwnItem=$ownItem; Load=$load; List=$list }
    $add.Add_Click({
        param($sender, $eventArgs)
        $view = $sender.FindForm()
        & $view.Tag.Load
        Update-BingThemeManager $view
    })
    try { Update-BingThemeManager $dialog; [void]$dialog.ShowDialog($parent) }
    finally { $dialog.Dispose() }
}

function global:Initialize-BingDesign($form, [string]$pfad) {
    $zustand = @{
        Name = 'System'; EigeneFarben = $null; Theme = $null; Palette = $null; Farben = $null
        Gradient = $null; Sammlung = @(); Auswahl = -1; KatalogId = ''; KatalogModus = ''
    }
    if (Test-Path -LiteralPath $pfad -PathType Leaf) {
        try {
            $daten = Get-Content -LiteralPath $pfad -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($daten.EigeneFarben) { $zustand.EigeneFarben = ConvertTo-BingDesign $daten.EigeneFarben }
            if ($daten.Theme) { $zustand.Theme = Read-BingTheme $daten.Theme }
            if ($daten.PSObject.Properties['Sammlung']) {
                $zustand.Sammlung = @($daten.Sammlung | Where-Object { $_ -and $_.Name })
                $zustand.Auswahl = [Math]::Min([Math]::Max(0, [int]$daten.Auswahl), $zustand.Sammlung.Count - 1)
            } elseif ($zustand.EigeneFarben -or $zustand.Theme) {
                $zustand.Sammlung = @(@{Name='Eigenes Design'; Farben=$zustand.EigeneFarben; Theme=$zustand.Theme})
                $zustand.Auswahl = 0
            }
            if ($daten.Name -eq 'Canva' -and $daten.KatalogId -is [string] -and
                $global:BingKatalogById.ContainsKey($daten.KatalogId) -and $daten.KatalogModus -cin @('light', 'dark')) {
                $zustand.Name = 'Canva'
                $zustand.KatalogId = $daten.KatalogId
                $zustand.KatalogModus = $daten.KatalogModus
            } elseif ($daten.Name -eq 'Eigenes Design' -and ($zustand.EigeneFarben -or $zustand.Theme)) {
                $zustand.Name = 'Eigenes Design'
            } elseif ($daten.Name -is [string] -and ($daten.Name -eq 'System' -or $global:BingDesigns.Contains($daten.Name))) {
                $zustand.Name = $daten.Name
            }
        } catch { $zustand.Name = 'System' }
    }

    $menu = New-Object Windows.Forms.MenuStrip
    $design = New-Object Windows.Forms.ToolStripMenuItem((Bing-T 'Design'))
    [void]$menu.Items.Add($design)
    Add-BingLocaleMenu $menu $form
    foreach ($element in $form.Controls) { $element.Top += $menu.Height }
    $form.ClientSize = New-Object Drawing.Size($form.ClientSize.Width, ($form.ClientSize.Height + $menu.Height))
    $form.Controls.Add($menu)
    $form.MainMenuStrip = $menu

    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 1500
    $anwenden = {
        $basis = $zustand.Name
        if ($basis -eq 'System') {
            $basis = if ((Get-BingSystemPalette) -eq 'dark') { 'Dunkel' } else { 'Hell' }
        }
        $theme = if ($basis -eq 'Eigenes Design') { $zustand.Theme } else { $global:BingStandardThemes[$basis] }
        $zustand.Gradient = $null
        if ($basis -eq 'Canva') {
            $zustand.Palette = $zustand.KatalogModus
            $katalogTheme = $global:BingKatalogById[$zustand.KatalogId]
            $palette = ConvertTo-BingDesign $katalogTheme.palettes.($zustand.Palette)
            $zustand.Farben = Get-BingDesignFarben 'Eigenes Design' $palette
        } elseif ($theme) {
            $zustand.Palette = Get-BingThemePalette $theme
            $palette = ConvertTo-BingDesign $theme.palettes.($zustand.Palette)
            $zustand.Farben = Get-BingDesignFarben 'Eigenes Design' $palette
            if ($theme.gradients) { $zustand.Gradient = $theme.gradients.($zustand.Palette) }
        } else {
            $zustand.Farben = Get-BingDesignFarben $basis $zustand.EigeneFarben
        }
        Set-BingDesign $form $zustand.Farben
        Set-BingHeaderGradient $menu $zustand.Gradient
        $timer.Enabled = $zustand.Name -eq 'System' -or
            ($zustand.Name -eq 'Eigenes Design' -and $zustand.Theme.mode -eq 'system')
    }.GetNewClosure()
    $timer.Add_Tick({
        if ($zustand.Palette -ne (Get-BingSystemPalette)) { & $anwenden }
    }.GetNewClosure())
    $menu.Add_SizeChanged({
        if ($zustand.Gradient) { Set-BingHeaderGradient $menu $zustand.Gradient }
    }.GetNewClosure())
    $form.Add_FormClosed({
        $timer.Stop()
        $timer.Dispose()
        if ($menu.BackgroundImage) { $menu.BackgroundImage.Dispose() }
    }.GetNewClosure())

    $katalog = $null
    $waehlen = {
        param([string]$name, $eigeneFarben, $theme, [array]$sammlung, [int]$auswahl, [string]$katalogId, [string]$katalogModus)
        Save-BingDesign $pfad @{
            Name = $name; EigeneFarben = $eigeneFarben; Theme = $theme; Sammlung = $sammlung; Auswahl = $auswahl
            KatalogId = $katalogId; KatalogModus = $katalogModus
        }
        $zustand.Name = $name
        $zustand.EigeneFarben = $eigeneFarben
        $zustand.Theme = $theme
        $zustand.Sammlung = $sammlung
        $zustand.Auswahl = $auswahl
        $zustand.KatalogId = $katalogId
        $zustand.KatalogModus = $katalogModus
        foreach ($eintrag in $design.DropDownItems) {
            if ($eintrag.Tag) { $eintrag.Checked = $eintrag.Tag -eq $name }
        }
        foreach ($palette in $design.DropDownItems['BingCanvaKatalog'].DropDownItems) {
            $palette.Checked = $name -eq 'Canva' -and $palette.Tag -eq $katalogId
            foreach ($modus in $palette.DropDownItems) {
                $modus.Checked = $palette.Checked -and $modus.Tag -eq $katalogModus
            }
        }
        & $anwenden
    }.GetNewClosure()

    foreach ($name in @('System') + @($global:BingDesigns.Keys)) {
        $eintrag = $design.DropDownItems.Add((Bing-T $name))
        $eintrag.Tag = $name
        $eintrag.Checked = $zustand.Name -eq $name
        $eintrag.Add_Click({
            param($sender, $ereignis)
            try { & $waehlen $sender.Tag $zustand.EigeneFarben $zustand.Theme $zustand.Sammlung $zustand.Auswahl }
            catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design') }
        }.GetNewClosure())
    }
    $katalog = $design.DropDownItems.Add('Canva')
    $katalog.Name = 'BingCanvaKatalog'
    $katalog.Tag = 'Canva'
    $katalog.Checked = $zustand.Name -eq 'Canva'
    foreach ($entry in $global:BingKatalog.themes) {
        $palette = $katalog.DropDownItems.Add($entry.name.Replace('&', '&&'))
        $palette.Tag = $entry.id
        $palette.Checked = $katalog.Checked -and $zustand.KatalogId -eq $entry.id
        foreach ($mode in 'light', 'dark') {
            $label = if ($mode -eq 'light') { 'Hell' } else { 'Dunkel' }
            $option = $palette.DropDownItems.Add((Bing-T $label))
            $option.Tag = $mode
            $option.Checked = $palette.Checked -and $zustand.KatalogModus -eq $mode
            $option.Add_Click({
                param($sender, $ereignis)
                try {
                    & $waehlen 'Canva' $zustand.EigeneFarben $zustand.Theme $zustand.Sammlung $zustand.Auswahl $sender.OwnerItem.Tag $sender.Tag
                } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design') }
            }.GetNewClosure())
        }
    }
    $eigene = $design.DropDownItems.Add((Bing-T 'Eigenes Design'))
    $eigene.Tag = 'Eigenes Design'
    $eigene.Checked = $zustand.Name -eq $eigene.Tag
    $eigene.Visible = $null -ne $zustand.EigeneFarben -or $null -ne $zustand.Theme
    $eigene.Add_Click({
        try { & $waehlen 'Eigenes Design' $zustand.EigeneFarben $zustand.Theme $zustand.Sammlung $zustand.Auswahl }
        catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Design') }
    }.GetNewClosure())
    [void]$design.DropDownItems.Add((New-Object Windows.Forms.ToolStripSeparator))
    $importieren = {
        $dialog = New-Object Windows.Forms.OpenFileDialog
        $dialog.Filter = 'Design (JSON)|*.json'
        try {
            if ($dialog.ShowDialog($form) -eq 'OK') {
                $entry = Read-BingThemeFile $dialog.FileName
                $sammlung = @($zustand.Sammlung) + @($entry)
                & $waehlen 'Eigenes Design' $entry.Farben $entry.Theme $sammlung ($sammlung.Count - 1)
                $eigene.Visible = $true
            }
        } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, (Bing-T 'Design konnte nicht geladen werden')) }
        finally { $dialog.Dispose() }
    }.GetNewClosure()
    $laden = $design.DropDownItems.Add((Bing-T 'Design-JSON laden ...'))
    $laden.Add_Click({ & $importieren }.GetNewClosure())
    $verwalten = $design.DropDownItems.Add((Bing-T 'Themes verwalten ...'))
    $verwalten.Add_Click({
        Show-BingThemeManager $form $zustand $waehlen $eigene $importieren
    }.GetNewClosure())
    $export = $design.DropDownItems.Add((Bing-T 'Design-Beispieldatei speichern ...'))
    $vorlage = $global:BingDesigns.Dunkel
    $export.Add_Click({
        $dialog = New-Object Windows.Forms.SaveFileDialog
        $dialog.Filter = 'Design (JSON)|*.json'
        $dialog.FileName = 'bing-design.json'
        try {
            if ($dialog.ShowDialog($form) -eq 'OK') {
                $vorlage | ConvertTo-Json | Set-Content -LiteralPath $dialog.FileName -Encoding UTF8
            }
        } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, (Bing-T 'Design konnte nicht gespeichert werden')) }
        finally { $dialog.Dispose() }
    }.GetNewClosure())

    & $anwenden
    return $zustand
}

foreach ($standard in 'Dunkel', 'Hell') {
    $entry = Read-BingThemeFile (Join-Path $PSScriptRoot "Design-$standard.json")
    $global:BingStandardThemes[$standard] = $entry.Theme
    $global:BingDesigns[$standard] = $entry.Farben
}

$global:BingKatalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Canva-Themes-Katalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$global:BingKatalogById = @{}
foreach ($entry in $global:BingKatalog.themes) {
    $global:BingKatalogById.Add($entry.id, (Read-BingTheme $entry))
}
