#Requires -Version 5.1

<#
.SYNOPSIS
    Remove-AAP - Removes the Exchange Online Application Access Policy and
    the mail-enabled security group for a given Service Principal, with
    per-item confirmation before each deletion.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------------------------------------------------------------------------
# CONFIGURATION
# ---------------------------------------------------------------------------
$script:TaskName   = 'Remove-AAP'
$script:LogDir     = 'C:\Logging\AAP Manager'
$script:Timestamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$script:LogFile    = Join-Path $script:LogDir "$($env:COMPUTERNAME)_$($script:Timestamp)_$($script:TaskName).log"
$script:ReportFile = Join-Path $script:LogDir "$($env:COMPUTERNAME)_$($script:Timestamp)_$($script:TaskName)-Report.csv"

if (-not (Test-Path $script:LogDir)) {
    New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
}

Write-Host ""
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host " AAP Manager - Remove-AAP" -ForegroundColor Cyan
Write-Host " Remove Service Principal Access (Policy + Group)" -ForegroundColor Cyan
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host ""

# ---------------------------------------------------------------------------
# LOGGING
# ---------------------------------------------------------------------------

# Writes a timestamped INFO/WARN/ERROR line to the console and the log file.
function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO'
    )
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line  = "[$stamp] [$Level] $Message"
    switch ($Level) {
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        'ERROR' { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }
    Add-Content -Path $script:LogFile -Value $line
}

Write-Log "Log file: $script:LogFile"

# ---------------------------------------------------------------------------
# EXCHANGE ONLINE CONNECTION
# ---------------------------------------------------------------------------

# Ensures the ExchangeOnlineManagement module is installed and a session is connected.
function Connect-AAPExchangeOnline {
    if (-not (Get-Module -ListAvailable -Name ExchangeOnlineManagement)) {
        $install = [System.Windows.Forms.MessageBox]::Show(
            "The ExchangeOnlineManagement module is not installed.`n`nInstall it now for the current user?",
            'Module Required',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question)
        if ($install -eq 'Yes') {
            Write-Log "Installing ExchangeOnlineManagement module for current user."
            Install-Module ExchangeOnlineManagement -Scope CurrentUser -Force -ErrorAction Stop
        } else {
            throw "ExchangeOnlineManagement module is required and was not installed."
        }
    }

    if (-not (Get-ConnectionInformation -ErrorAction SilentlyContinue)) {
        Write-Log "Connecting to Exchange Online (interactive sign-in)..."
        Connect-ExchangeOnline -ShowBanner:$false -ErrorAction Stop
        Write-Log "Connected to Exchange Online."
    } else {
        Write-Log "Reusing existing Exchange Online session."
    }
}

# ---------------------------------------------------------------------------
# CORE LOGIC
# ---------------------------------------------------------------------------

# Adds one color-coded row (Item/Name/Status/Detail) to the results grid.
function Add-ResultRow {
    param(
        [System.Windows.Forms.DataGridView]$Grid,
        [string]$Item,
        [string]$Name,
        [string]$Status,
        [string]$Detail
    )
    $rowIndex = $Grid.Rows.Add($Item, $Name, $Status, $Detail)
    $row = $Grid.Rows[$rowIndex]
    if ($Status -eq 'Removed') {
        $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(0, 128, 0)
    } elseif ($Status -eq 'Failed') {
        $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(200, 0, 0)
    } elseif ($Status -in @('Not Found', 'Skipped (user declined)')) {
        $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(153, 153, 153)
    }
    $Grid.FirstDisplayedScrollingRowIndex = $rowIndex
}

# Writes the per-item results to the report CSV.
function Export-Report {
    param([array]$Rows)
    $Rows | Export-Csv -Path $script:ReportFile -NoTypeInformation -Encoding UTF8
}

# Removes the Application Access Policy and the mail-enabled security group for a Service Principal.
# Each deletion is confirmed individually before it runs.
function Invoke-RemoveAAP {
    param(
        [string]$ServicePrincipalName,
        [System.Windows.Forms.DataGridView]$ResultsGrid,
        [System.Windows.Forms.Label]$StatusLabel
    )

    $ResultsGrid.Rows.Clear()
    $reportRows = @()

    $groupName  = "${ServicePrincipalName}_AccessPolicyGroup"
    $policyName = "${ServicePrincipalName}_ApplicationAccessPolicy"

    try {
        Connect-AAPExchangeOnline
    } catch {
        Write-Log "Failed to connect to Exchange Online: $($_.Exception.Message)" -Level ERROR
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Connection Failed', 'OK', 'Error') | Out-Null
        return
    }

    $policy = Get-ApplicationAccessPolicy -ErrorAction SilentlyContinue | Where-Object { $_.Description -eq $policyName }
    $group  = Get-DistributionGroup -Identity $groupName -ErrorAction SilentlyContinue

    if (-not $policy -and -not $group) {
        Write-Log "Nothing found for '$ServicePrincipalName' - no matching policy or group." -Level WARN
        [System.Windows.Forms.MessageBox]::Show(
            "No Application Access Policy or group matching '$ServicePrincipalName' was found.",
            'Nothing To Remove', 'OK', 'Information') | Out-Null
        $StatusLabel.Text = 'Nothing to remove.'
        return
    }

    # ---- Application Access Policy ----
    $policyStatus = 'Not Found'
    $policyDetail = ''
    if ($policy) {
        $confirmPolicy = [System.Windows.Forms.MessageBox]::Show(
            "This will permanently remove the Application Access Policy:`n`n$($policy.Description)`nAppId: $($policy.AppId)`n`nThis cannot be undone. Continue?",
            'Confirm Removal - Application Access Policy',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning)
        if ($confirmPolicy -eq [System.Windows.Forms.DialogResult]::Yes) {
            try {
                Remove-ApplicationAccessPolicy -Identity $policy.Identity -Confirm:$false -ErrorAction Stop
                $policyStatus = 'Removed'
                Write-Log "Removed Application Access Policy '$policyName'."
            } catch {
                $policyStatus = 'Failed'
                $policyDetail = $_.Exception.Message
                Write-Log "Failed to remove policy '$policyName': $policyDetail" -Level ERROR
            }
        } else {
            $policyStatus = 'Skipped (user declined)'
            Write-Log "User declined removal of policy '$policyName'." -Level WARN
        }
    } else {
        Write-Log "No Application Access Policy found matching '$policyName'." -Level WARN
    }
    $reportRows += [PSCustomObject]@{ Item = 'Policy'; Name = $policyName; Status = $policyStatus; Detail = $policyDetail }
    Add-ResultRow -Grid $ResultsGrid -Item 'Policy' -Name $policyName -Status $policyStatus -Detail $policyDetail

    # ---- Mail-enabled security group ----
    $groupStatus = 'Not Found'
    $groupDetail = ''
    if ($group) {
        $memberCount = @(Get-DistributionGroupMember -Identity $groupName -ResultSize Unlimited -ErrorAction SilentlyContinue).Count
        $confirmGroup = [System.Windows.Forms.MessageBox]::Show(
            "This will permanently remove the mail-enabled security group:`n`n$groupName`n$memberCount member(s)`n`nThis cannot be undone. Continue?",
            'Confirm Removal - Security Group',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning)
        if ($confirmGroup -eq [System.Windows.Forms.DialogResult]::Yes) {
            try {
                Remove-DistributionGroup -Identity $groupName -Confirm:$false -ErrorAction Stop
                $groupStatus = 'Removed'
                Write-Log "Removed mail-enabled security group '$groupName'."
            } catch {
                $groupStatus = 'Failed'
                $groupDetail = $_.Exception.Message
                Write-Log "Failed to remove group '$groupName': $groupDetail" -Level ERROR
            }
        } else {
            $groupStatus = 'Skipped (user declined)'
            Write-Log "User declined removal of group '$groupName'." -Level WARN
        }
    } else {
        Write-Log "No group found matching '$groupName'." -Level WARN
    }
    $reportRows += [PSCustomObject]@{ Item = 'Group'; Name = $groupName; Status = $groupStatus; Detail = $groupDetail }
    Add-ResultRow -Grid $ResultsGrid -Item 'Group' -Name $groupName -Status $groupStatus -Detail $groupDetail

    Export-Report -Rows $reportRows
    Write-Log "Report written to $script:ReportFile"
    $StatusLabel.Text = "Done. Report: $script:ReportFile"
}

# ---------------------------------------------------------------------------
# GUI
# ---------------------------------------------------------------------------

$BrandBlue      = [System.Drawing.ColorTranslator]::FromHtml('#008BC7')
$BrandTextDark  = [System.Drawing.ColorTranslator]::FromHtml('#262626')
$BrandTextMuted = [System.Drawing.ColorTranslator]::FromHtml('#999999')

$form                 = New-Object System.Windows.Forms.Form
$form.Text            = 'Remove Service Principal Access'
$form.Size            = New-Object System.Drawing.Size(760, 480)
$form.StartPosition   = 'CenterScreen'
$form.BackColor       = [System.Drawing.Color]::White
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox     = $false
$form.Font            = New-Object System.Drawing.Font('Segoe UI', 9)

$header           = New-Object System.Windows.Forms.Panel
$header.Size      = New-Object System.Drawing.Size(760, 60)
$header.Location  = New-Object System.Drawing.Point(0, 0)
$header.BackColor = $BrandBlue
$form.Controls.Add($header)

$hdrTitle           = New-Object System.Windows.Forms.Label
$hdrTitle.Text      = 'Remove Service Principal Access'
$hdrTitle.Font      = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
$hdrTitle.ForeColor = [System.Drawing.Color]::White
$hdrTitle.Location  = New-Object System.Drawing.Point(18, 8)
$hdrTitle.Size      = New-Object System.Drawing.Size(600, 26)
$hdrTitle.BackColor = [System.Drawing.Color]::Transparent
$header.Controls.Add($hdrTitle)

$hdrSub           = New-Object System.Windows.Forms.Label
$hdrSub.Text      = 'Removes the Application Access Policy and the security group. Each deletion is confirmed.'
$hdrSub.Font      = New-Object System.Drawing.Font('Segoe UI', 8)
$hdrSub.ForeColor = [System.Drawing.Color]::White
$hdrSub.Location  = New-Object System.Drawing.Point(20, 36)
$hdrSub.Size      = New-Object System.Drawing.Size(700, 18)
$hdrSub.BackColor = [System.Drawing.Color]::Transparent
$header.Controls.Add($hdrSub)

# Service Principal Name
$spLbl           = New-Object System.Windows.Forms.Label
$spLbl.Text      = 'Service Principal Name'
$spLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$spLbl.ForeColor = $BrandTextDark
$spLbl.Location  = New-Object System.Drawing.Point(20, 74)
$spLbl.Size      = New-Object System.Drawing.Size(400, 16)
$form.Controls.Add($spLbl)

$spBox          = New-Object System.Windows.Forms.TextBox
$spBox.Location = New-Object System.Drawing.Point(20, 92)
$spBox.Size     = New-Object System.Drawing.Size(700, 24)
$spBox.Font     = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($spBox)

# Auto-generated name preview
$previewLbl           = New-Object System.Windows.Forms.Label
$previewLbl.Text      = 'Group: (enter a Service Principal Name)     Policy: (enter a Service Principal Name)'
$previewLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Italic)
$previewLbl.ForeColor = $BrandTextMuted
$previewLbl.Location  = New-Object System.Drawing.Point(20, 124)
$previewLbl.Size      = New-Object System.Drawing.Size(700, 18)
$form.Controls.Add($previewLbl)

$spBox.Add_TextChanged({
    $name = $spBox.Text.Trim()
    if ($name) {
        $previewLbl.Text = "Group: ${name}_AccessPolicyGroup     Policy: ${name}_ApplicationAccessPolicy"
    } else {
        $previewLbl.Text = 'Group: (enter a Service Principal Name)     Policy: (enter a Service Principal Name)'
    }
})

# Results grid
$grid                       = New-Object System.Windows.Forms.DataGridView
$grid.Location              = New-Object System.Drawing.Point(20, 156)
$grid.Size                  = New-Object System.Drawing.Size(700, 220)
$grid.ReadOnly              = $true
$grid.AllowUserToAddRows    = $false
$grid.AllowUserToDeleteRows = $false
$grid.RowHeadersVisible     = $false
$grid.AutoSizeColumnsMode   = 'Fill'
$grid.BackgroundColor       = [System.Drawing.Color]::White
$grid.Columns.Add('Item', 'Item') | Out-Null
$grid.Columns.Add('Name', 'Name') | Out-Null
$grid.Columns.Add('Status', 'Status') | Out-Null
$grid.Columns.Add('Detail', 'Detail') | Out-Null
$form.Controls.Add($grid)

# Status label
$statusLbl           = New-Object System.Windows.Forms.Label
$statusLbl.Text      = 'Ready.'
$statusLbl.Location  = New-Object System.Drawing.Point(20, 388)
$statusLbl.Size      = New-Object System.Drawing.Size(540, 22)
$statusLbl.ForeColor = $BrandTextMuted
$statusLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($statusLbl)

# Remove button
$removeBtn           = New-Object System.Windows.Forms.Button
$removeBtn.Text      = 'Remove'
$removeBtn.Size      = New-Object System.Drawing.Size(140, 36)
$removeBtn.Location  = New-Object System.Drawing.Point(580, 382)
$removeBtn.BackColor = $BrandBlue
$removeBtn.ForeColor = [System.Drawing.Color]::White
$removeBtn.FlatStyle = 'Flat'
$removeBtn.FlatAppearance.BorderSize = 0
$removeBtn.Font      = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$removeBtn.Add_Click({
    $spName = $spBox.Text.Trim()

    if (-not $spName) {
        [System.Windows.Forms.MessageBox]::Show('Service Principal Name is required.', 'Missing Input', 'OK', 'Warning') | Out-Null
        return
    }

    $removeBtn.Enabled = $false
    $statusLbl.Text = 'Working...'
    $form.Refresh()
    try {
        Invoke-RemoveAAP -ServicePrincipalName $spName -ResultsGrid $grid -StatusLabel $statusLbl
    } catch {
        Write-Log "Unhandled error: $($_.Exception.Message)" -Level ERROR
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Error', 'OK', 'Error') | Out-Null
    } finally {
        $removeBtn.Enabled = $true
    }
})
$form.Controls.Add($removeBtn)

[void]$form.ShowDialog()
$form.Dispose()

# ---------------------------------------------------------------------------
# CLEANUP
# ---------------------------------------------------------------------------
if (Get-ConnectionInformation -ErrorAction SilentlyContinue) {
    Disconnect-ExchangeOnline -Confirm:$false | Out-Null
    Write-Log "Disconnected from Exchange Online."
}
