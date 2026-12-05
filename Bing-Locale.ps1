
$global:BingCatalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Bing-Locale.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$global:BingUiState = @{ Language = 'de'; Selected = 'de'; Auto = $false; Pending = $false }
$global:BingUiPath = ''
$global:BingVersion = [version]'1.0.2'
$global:BingRepo = 'OG-KrizNice/Bing-Archiv-Wallpaper-Downloader'

function global:Bing-T([string]$key) {
    if ($global:BingUiState.Language -eq 'de') { return $key }
    $entry = $global:BingCatalog.labels.PSObject.Properties[$key]
    if ($entry) {
        $value = $entry.Value.PSObject.Properties[$global:BingUiState.Language]
        if ($value -and $value.Value -is [string]) { return $value.Value }
    }
    return $key
}

function global:Initialize-BingLocale([string]$path) {
    $global:BingUiPath = $path
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        try {
            $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($saved.language -is [string] -and $global:BingCatalog.languages.PSObject.Properties[$saved.language]) { $global:BingUiState.Language = $saved.language }
            $global:BingUiState.Auto = $saved.autoUpdate -eq $true
        } catch { }
    }
}

function global:Save-BingLocale([string]$lang, [bool]$autoUpdate) {
    if (!$global:BingCatalog.languages.PSObject.Properties[$lang]) { throw 'Unsupported language' }
    $path = $global:BingUiPath
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    $temp = $path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $json = @{ language = $lang; autoUpdate = $autoUpdate } | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($temp, $json, (New-Object Text.UTF8Encoding($false)))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $path) }
    } finally { [IO.File]::Delete($temp) }
}

function global:Get-BingUpdate($release) {
    if ($release.prerelease -or $release.draft -or $release.tag_name -notmatch '\Av(\d+\.\d+\.\d+)\z') { return $null }
    $tag = $release.tag_name
    $parsed = [version]'0.0.0'
    if (![version]::TryParse($Matches[1], [ref]$parsed) -or $parsed -le $global:BingVersion) { return $null }
    $url = 'https://github.com/' + $global:BingRepo + '/releases/download/' + $tag + '/Bing-Archiv.exe'
    foreach ($asset in $release.assets) {
        if ($asset.name -eq 'Bing-Archiv.exe' -and $asset.browser_download_url -ceq $url) { return $url }
    }
    return $null
}

function global:Start-BingUpdateCheck($form, [bool]$automatic) {
    if ($global:BingUiState.Pending) { return }
    $global:BingUiState.Pending = $true
    $p = [PowerShell]::Create()
    $null = $p.AddScript({
        $ErrorActionPreference = 'Stop'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-RestMethod 'https://api.github.com/repos/OG-KrizNice/Bing-Archiv-Wallpaper-Downloader/releases/latest' -Headers @{'User-Agent'='Bing-Archiv-Windows'} -TimeoutSec 7
    })
    $handle = $p.BeginInvoke()
    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 200
    $timer.Add_Tick({
        if (!$handle.IsCompleted) { return }
        $timer.Stop()
        try {
            $release = $p.EndInvoke($handle) | Select-Object -First 1
            $url = Get-BingUpdate $release
            if ($url) {
                if ([Windows.Forms.MessageBox]::Show($form, (Bing-T 'Neues App-Update verfügbar. GitHub öffnen?'), (Bing-T 'App-Update prüfen'), 'YesNo', 'Information') -eq 'Yes') {
                    Start-Process $url
                }
            } elseif (!$automatic) {
                [void][Windows.Forms.MessageBox]::Show($form, ((Bing-T 'Version {version}. Kein Update gefunden.').Replace('{version}', $global:BingVersion.ToString())), (Bing-T 'App-Update prüfen'))
            }
        } catch {
            if (!$automatic) { [void][Windows.Forms.MessageBox]::Show($form, (Bing-T 'Updateprüfung fehlgeschlagen'), (Bing-T 'App-Update prüfen')) }
        } finally {
            $global:BingUiState.Pending = $false
            $p.Dispose()
            $timer.Dispose()
        }
    }.GetNewClosure())
    $form.Add_FormClosed({
        if ($timer.Enabled) {
            $timer.Stop()
            $p.BeginStop($null, $null) | Out-Null
            $timer.Dispose()
        }
    }.GetNewClosure())
    $timer.Start()
}

function global:Add-BingLocaleMenu($menu,$form) {
    $languageMenu = New-Object Windows.Forms.ToolStripMenuItem((Bing-T 'Sprache'))
    $global:BingUiState.Selected = $global:BingUiState.Language
    foreach ($language in $global:BingCatalog.languages.PSObject.Properties) {
        $item = $languageMenu.DropDownItems.Add([string]$language.Value)
        $item.Tag = [string]$language.Name
        $item.Checked = $item.Tag -eq $global:BingUiState.Language
        $item.Add_Click({
            try {
                Save-BingLocale ([string]$this.Tag) $global:BingUiState.Auto
                $global:BingUiState.Selected = [string]$this.Tag
                foreach ($choice in $languageMenu.DropDownItems) { $choice.Checked = $choice.Tag -eq $global:BingUiState.Selected }
                [void][Windows.Forms.MessageBox]::Show($form, (Bing-T 'Sprachwechsel nach dem nächsten Start'), (Bing-T 'Sprache'))
            } catch { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, (Bing-T 'Fehler')) }
        }.GetNewClosure())
    }
    [void]$menu.Items.Add($languageMenu)
    $updateMenu = New-Object Windows.Forms.ToolStripMenuItem((Bing-T 'App-Update prüfen'))
    $check = $updateMenu.DropDownItems.Add((Bing-T 'App-Update prüfen'))
    $check.Add_Click({ Start-BingUpdateCheck $form $false }.GetNewClosure())
    $auto = $updateMenu.DropDownItems.Add((Bing-T 'Beim Start automatisch auf App-Updates prüfen'))
    $auto.Checked = $global:BingUiState.Auto
    $auto.CheckOnClick = $true
    $auto.Add_Click({
        try {
            Save-BingLocale $global:BingUiState.Selected ([bool]$this.Checked)
            $global:BingUiState.Auto = [bool]$this.Checked
        } catch {
            $this.Checked = $global:BingUiState.Auto
            [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, (Bing-T 'Fehler'))
        }
    }.GetNewClosure())
    [void]$menu.Items.Add($updateMenu)
    if ($global:BingUiState.Auto) { $form.Add_Shown({ Start-BingUpdateCheck $form $true }.GetNewClosure()) }
}
