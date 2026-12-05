function Show-BingFortschritt($eltern, [string[]]$argumente, [string]$arbeitsordner, $farben) {
    if (-not ('BingProzess' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'Bing-Prozess.cs')
    }
    $fenster = New-Object Windows.Forms.Form
    $fenster.Text = (Bing-T 'Bing-Archiv - Fortschritt')
    $fenster.ShowInTaskbar = $false
    $fenster.StartPosition = 'CenterParent'
    $fenster.ClientSize = New-Object Drawing.Size(800, 490)
    $fenster.MinimumSize = New-Object Drawing.Size(470, 300)

    $status = New-Object Windows.Forms.Label
    $status.Text = (Bing-T 'Bing-Archiv arbeitet ...')
    $status.Tag = 'BingStatus'
    $status.SetBounds(12, 12, 776, 22)
    $status.Anchor = 'Top, Left, Right'
    $fenster.Controls.Add($status)

    $ausgabe = New-Object Windows.Forms.RichTextBox
    $ausgabe.ReadOnly = $true
    $ausgabe.DetectUrls = $false
    $ausgabe.Font = New-Object Drawing.Font('Consolas', 10)
    $ausgabe.SetBounds(12, 40, 776, 400)
    $ausgabe.Anchor = 'Top, Bottom, Left, Right'
    $fenster.Controls.Add($ausgabe)

    $schliessen = New-Object Windows.Forms.Button
    $schliessen.Text = (Bing-T 'Schliessen')
    $schliessen.SetBounds(660, 450, 128, 28)
    $schliessen.Anchor = 'Bottom, Right'
    $schliessen.Enabled = $false
    $fenster.Controls.Add($schliessen)
    if ($farben) { Set-BingDesign $fenster $farben }

    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 150
    $prozess = $null
    try {
        $prozess = New-Object BingProzess(($argumente -join ' '), $arbeitsordner)
        $schliessen.Add_Click({ $fenster.Close() })
        $fenster.Add_FormClosing({
            param($sender, $ereignis)
            if ($ereignis.CloseReason -eq 'UserClosing' -and -not $schliessen.Enabled) {
                $ereignis.Cancel = $true
                $status.Text = (Bing-T 'Bing-Archiv arbeitet. Das Fenster kann nach Abschluss geschlossen werden.')
            }
        })
        $timer.Add_Tick({
            if ($prozess.HasExited) {
                $code = $prozess.Finish()
                $timer.Stop()
                $status.Text = if ($code -eq 0) { (Bing-T 'Lauf beendet. Details stehen im Protokoll.') }
                    else { "Lauf mit Fehlercode $code beendet. Details stehen im Protokoll." }
                if ($code -ne 0 -and $farben) { $status.ForeColor = $farben.error }
                $schliessen.Enabled = $true
            }
            $text = $prozess.ReadOutput()
            if ($text) {
                $ausgabe.AppendText($text)
                $ausgabe.ScrollToCaret()
            }
        })
        $timer.Start()
        [void]$fenster.ShowDialog($eltern)
    }
    finally {
        $timer.Dispose()
        if ($prozess) { $prozess.Dispose() }
        $fenster.Dispose()
    }
}
