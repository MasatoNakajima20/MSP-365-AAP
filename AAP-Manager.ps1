#Requires -Version 5.1

<#
.SYNOPSIS
    AAP Manager - GUI launcher for creating and removing Exchange Online
    Application Access Policies, their scoping mail-enabled security groups,
    and Service Principal access.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:Version = '0.1.0'

# Action catalog. Add new actions here as PSCustomObjects.
$script:Actions = @(
    [PSCustomObject]@{
        Title       = 'Create Service Principal Access'
        Description = 'Creates a mail-enabled security group, adds members, and creates the Application Access Policy scoping a Service Principal to those mailboxes.'
        File        = 'Modules\Create-AAP.ps1'
    }
    [PSCustomObject]@{
        Title       = 'Remove Service Principal Access'
        Description = 'Removes the Application Access Policy and the mail-enabled security group for a given Service Principal, with confirmation.'
        File        = 'Modules\Remove-AAP.ps1'
    }
)

# Brand palette
$BrandBlue      = [System.Drawing.ColorTranslator]::FromHtml('#008BC7')
$BrandBlueLight = [System.Drawing.ColorTranslator]::FromHtml('#E6F4FA')
$BrandTextDark  = [System.Drawing.ColorTranslator]::FromHtml('#262626')
$BrandTextMuted = [System.Drawing.ColorTranslator]::FromHtml('#999999')

#region ── ACTIONS ────────────────────────────────────────────────────────────

# Launches the module script for the selected action in a new PowerShell process.
function Invoke-Action {
    param([PSCustomObject]$Action, [System.Windows.Forms.Label]$StatusLabel)

    $localPath = Join-Path $PSScriptRoot $Action.File

    if (-not (Test-Path $localPath)) {
        [System.Windows.Forms.MessageBox]::Show(
            "Module file not found:`n$localPath",
            'Module Not Found',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
        return
    }

    $psExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }
    try {
        Start-Process -FilePath $psExe -ArgumentList @(
            '-ExecutionPolicy', 'Bypass',
            '-File', "`"$localPath`""
        ) | Out-Null
        $StatusLabel.Text = "Launched: $($Action.Title)"
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Could not launch module.`n`n$($_.Exception.Message)",
            'Launch Error',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    }
}

#endregion

#region ── DIALOGS ────────────────────────────────────────────────────────────

# Shows the About dialog with version and description.
function Show-AboutDialog {
    $about               = New-Object System.Windows.Forms.Form
    $about.Text          = 'About AAP Manager'
    $about.Size          = New-Object System.Drawing.Size(420, 220)
    $about.StartPosition = 'CenterParent'
    $about.FormBorderStyle = 'FixedDialog'
    $about.MinimizeBox   = $false
    $about.MaximizeBox   = $false
    $about.BackColor     = [System.Drawing.Color]::White
    $about.Font          = New-Object System.Drawing.Font('Segoe UI', 9)

    $hdr           = New-Object System.Windows.Forms.Panel
    $hdr.Size      = New-Object System.Drawing.Size(420, 60)
    $hdr.Location  = New-Object System.Drawing.Point(0, 0)
    $hdr.BackColor = $BrandBlue
    $about.Controls.Add($hdr)

    $hdrTitle           = New-Object System.Windows.Forms.Label
    $hdrTitle.Text      = 'AAP Manager'
    $hdrTitle.Font      = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
    $hdrTitle.ForeColor = [System.Drawing.Color]::White
    $hdrTitle.Location  = New-Object System.Drawing.Point(18, 8)
    $hdrTitle.Size      = New-Object System.Drawing.Size(380, 26)
    $hdrTitle.BackColor = [System.Drawing.Color]::Transparent
    $hdr.Controls.Add($hdrTitle)

    $hdrVer           = New-Object System.Windows.Forms.Label
    $hdrVer.Text      = "Version $script:Version"
    $hdrVer.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
    $hdrVer.ForeColor = [System.Drawing.Color]::White
    $hdrVer.Location  = New-Object System.Drawing.Point(20, 36)
    $hdrVer.Size      = New-Object System.Drawing.Size(380, 18)
    $hdrVer.BackColor = [System.Drawing.Color]::Transparent
    $hdr.Controls.Add($hdrVer)

    $descLbl           = New-Object System.Windows.Forms.Label
    $descLbl.Text      = 'GUI launcher for Service Principal / Application Access Policy management.'
    $descLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
    $descLbl.ForeColor = $BrandTextDark
    $descLbl.Location  = New-Object System.Drawing.Point(20, 76)
    $descLbl.Size      = New-Object System.Drawing.Size(375, 40)
    $about.Controls.Add($descLbl)

    $okBtn           = New-Object System.Windows.Forms.Button
    $okBtn.Text      = 'OK'
    $okBtn.Size      = New-Object System.Drawing.Size(90, 30)
    $okBtn.Location  = New-Object System.Drawing.Point(305, 148)
    $okBtn.BackColor = $BrandBlue
    $okBtn.ForeColor = [System.Drawing.Color]::White
    $okBtn.FlatStyle = 'Flat'
    $okBtn.FlatAppearance.BorderSize = 0
    $okBtn.Font      = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $okBtn.Add_Click({ $about.Close() })
    $about.AcceptButton = $okBtn
    $about.Controls.Add($okBtn)

    [void]$about.ShowDialog()
    $about.Dispose()
}

#endregion

#region ── MAIN FORM ──────────────────────────────────────────────────────────

$form               = New-Object System.Windows.Forms.Form
$form.Text          = "AAP Manager  -  $script:Version"
$form.Size          = New-Object System.Drawing.Size(900, 420)
$form.AutoScaleMode = 'Dpi'
$form.StartPosition = 'CenterScreen'
$form.BackColor     = [System.Drawing.Color]::White
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox   = $false
$form.Font          = New-Object System.Drawing.Font('Segoe UI', 9)

# ----- header -----
$header           = New-Object System.Windows.Forms.Panel
$header.Size      = New-Object System.Drawing.Size(900, 72)
$header.Location  = New-Object System.Drawing.Point(0, 0)
$header.BackColor = $BrandBlue
$form.Controls.Add($header)

$titleLbl           = New-Object System.Windows.Forms.Label
$titleLbl.Text      = 'AAP Manager'
$titleLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Bold)
$titleLbl.ForeColor = [System.Drawing.Color]::White
$titleLbl.Location  = New-Object System.Drawing.Point(20, 10)
$titleLbl.Size      = New-Object System.Drawing.Size(600, 30)
$titleLbl.BackColor = [System.Drawing.Color]::Transparent
$header.Controls.Add($titleLbl)

$subLbl           = New-Object System.Windows.Forms.Label
$subLbl.Text      = 'Select an action to run.'
$subLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
$subLbl.ForeColor = [System.Drawing.Color]::White
$subLbl.Location  = New-Object System.Drawing.Point(22, 42)
$subLbl.Size      = New-Object System.Drawing.Size(700, 20)
$subLbl.BackColor = [System.Drawing.Color]::Transparent
$header.Controls.Add($subLbl)

# Forward-declare so card click handlers can reach it
$statusLbl = New-Object System.Windows.Forms.Label

# ----- action list -----
$list               = New-Object System.Windows.Forms.FlowLayoutPanel
$list.Location      = New-Object System.Drawing.Point(15, 85)
$list.Size          = New-Object System.Drawing.Size(865, 245)
$list.FlowDirection = 'TopDown'
$list.WrapContents  = $false
$list.AutoScroll    = $true
$list.BackColor     = [System.Drawing.Color]::White
$form.Controls.Add($list)

# Builds one clickable action card (title, description, Run button) for the action list.
function New-ActionCard {
    param([PSCustomObject]$Action, [System.Windows.Forms.Label]$StatusLabel)

    $card             = New-Object System.Windows.Forms.Panel
    $card.Size        = New-Object System.Drawing.Size(840, 76)
    $card.Margin      = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $card.BackColor   = $BrandBlueLight
    $card.BorderStyle = 'FixedSingle'

    $modTitleLbl           = New-Object System.Windows.Forms.Label
    $modTitleLbl.Text      = $Action.Title
    $modTitleLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $modTitleLbl.ForeColor = $BrandTextDark
    $modTitleLbl.Location  = New-Object System.Drawing.Point(12, 12)
    $modTitleLbl.Size      = New-Object System.Drawing.Size(700, 22)
    $modTitleLbl.BackColor = [System.Drawing.Color]::Transparent
    $card.Controls.Add($modTitleLbl)

    $descLbl           = New-Object System.Windows.Forms.Label
    $descLbl.Text      = $Action.Description
    $descLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
    $descLbl.ForeColor = $BrandTextDark
    $descLbl.Location  = New-Object System.Drawing.Point(12, 38)
    $descLbl.Size      = New-Object System.Drawing.Size(700, 28)
    $descLbl.BackColor = [System.Drawing.Color]::Transparent
    $card.Controls.Add($descLbl)

    $runBtn           = New-Object System.Windows.Forms.Button
    $runBtn.Text      = 'Run'
    $runBtn.Size      = New-Object System.Drawing.Size(120, 40)
    $runBtn.Location  = New-Object System.Drawing.Point(706, 18)
    $runBtn.BackColor = $BrandBlue
    $runBtn.ForeColor = [System.Drawing.Color]::White
    $runBtn.FlatStyle = 'Flat'
    $runBtn.FlatAppearance.BorderSize = 0
    $runBtn.Font      = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $runBtn.Cursor    = [System.Windows.Forms.Cursors]::Hand
    $localAction = $Action
    $localStatus = $StatusLabel
    $runBtn.Add_Click({ Invoke-Action -Action $localAction -StatusLabel $localStatus }.GetNewClosure())
    $card.Controls.Add($runBtn)

    return $card
}

foreach ($action in $script:Actions) {
    $card = New-ActionCard -Action $action -StatusLabel $statusLbl
    $list.Controls.Add($card)
}

# ----- footer -----
$statusLbl.Text      = 'Ready.'
$statusLbl.Location  = New-Object System.Drawing.Point(18, 340)
$statusLbl.Size      = New-Object System.Drawing.Size(674, 22)
$statusLbl.TextAlign = 'MiddleLeft'
$statusLbl.ForeColor = $BrandTextMuted
$statusLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($statusLbl)

$aboutBtn           = New-Object System.Windows.Forms.Button
$aboutBtn.Text      = 'About'
$aboutBtn.Size      = New-Object System.Drawing.Size(90, 32)
$aboutBtn.Location  = New-Object System.Drawing.Point(700, 335)
$aboutBtn.FlatStyle = 'Flat'
$aboutBtn.BackColor = [System.Drawing.Color]::White
$aboutBtn.ForeColor = $BrandTextDark
$aboutBtn.Add_Click({ Show-AboutDialog })
$form.Controls.Add($aboutBtn)

$closeBtn           = New-Object System.Windows.Forms.Button
$closeBtn.Text      = 'Close'
$closeBtn.Size      = New-Object System.Drawing.Size(90, 32)
$closeBtn.Location  = New-Object System.Drawing.Point(796, 335)
$closeBtn.FlatStyle = 'Flat'
$closeBtn.BackColor = [System.Drawing.Color]::White
$closeBtn.ForeColor = $BrandTextDark
$closeBtn.Add_Click({ $form.Close() })
$form.Controls.Add($closeBtn)

[void]$form.ShowDialog()
$form.Dispose()

#endregion
