#Requires -Version 5.1

<#
.SYNOPSIS
    Create-AAP - Creates a mail-enabled security group, adds members, and
    creates an Exchange Online Application Access Policy scoping a Service
    Principal to that group.
#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------------------------------------------------------------------------
# CONFIGURATION
# ---------------------------------------------------------------------------
$script:TaskName   = 'Create-AAP'
$script:LogDir     = 'C:\Logging\AAP Manager'
$script:Timestamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$script:LogFile    = Join-Path $script:LogDir "$($env:COMPUTERNAME)_$($script:Timestamp)_$($script:TaskName).log"
$script:ReportFile = Join-Path $script:LogDir "$($env:COMPUTERNAME)_$($script:Timestamp)_$($script:TaskName)-Report.csv"

if (-not (Test-Path $script:LogDir)) {
    New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
}

Write-Host ""
Write-Host "===============================================================" -ForegroundColor Cyan
Write-Host " AAP Manager - Create-AAP" -ForegroundColor Cyan
Write-Host " Create Service Principal Access (Group + Policy)" -ForegroundColor Cyan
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
    if ($Status -in @('Created', 'Added', 'Reused')) {
        $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(0, 128, 0)
    } elseif ($Status -eq 'Failed') {
        $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::FromArgb(200, 0, 0)
    }
    $Grid.FirstDisplayedScrollingRowIndex = $rowIndex
}

# Writes the per-item results to the report CSV.
function Export-Report {
    param([array]$Rows)
    $Rows | Export-Csv -Path $script:ReportFile -NoTypeInformation -Encoding UTF8
}

# Creates the mail-enabled security group, adds members, and creates the Application Access Policy.
function Invoke-CreateAAP {
    param(
        [string]$ServicePrincipalName,
        [string]$EntraAppId,
        [string[]]$Emails,
        [System.Windows.Forms.DataGridView]$ResultsGrid,
        [System.Windows.Forms.Label]$StatusLabel
    )

    $ResultsGrid.Rows.Clear()
    $reportRows = @()

    $groupName  = "${ServicePrincipalName}_AccessPolicyGroup"
    $policyName = "${ServicePrincipalName}_ApplicationAccessPolicy"
    $groupAlias = ($groupName -replace '[^a-zA-Z0-9]', '')

    try {
        Connect-AAPExchangeOnline
    } catch {
        Write-Log "Failed to connect to Exchange Online: $($_.Exception.Message)" -Level ERROR
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Connection Failed', 'OK', 'Error') | Out-Null
        return
    }

    # ---- Mail-enabled security group ----
    $groupStatus = 'Failed'
    $groupDetail = ''
    try {
        $existingGroup = Get-DistributionGroup -Identity $groupName -ErrorAction SilentlyContinue
        if ($existingGroup) {
            Write-Log "Group '$groupName' already exists. Reusing it." -Level WARN
            $groupStatus = 'Reused'
            $groupDetail = 'Already existed'
        } else {
            New-DistributionGroup -Name $groupName -Alias $groupAlias -Type Security -ErrorAction Stop | Out-Null
            Write-Log "Created mail-enabled security group '$groupName'."
            $groupStatus = 'Created'
        }
    } catch {
        $groupDetail = $_.Exception.Message
        Write-Log "Failed to create group '$groupName': $groupDetail" -Level ERROR
    }
    $reportRows += [PSCustomObject]@{ Item = 'Group'; Name = $groupName; Status = $groupStatus; Detail = $groupDetail }
    Add-ResultRow -Grid $ResultsGrid -Item 'Group' -Name $groupName -Status $groupStatus -Detail $groupDetail

    if ($groupStatus -eq 'Failed') {
        Export-Report -Rows $reportRows
        $StatusLabel.Text = 'Group creation failed - see log.'
        return
    }

    # Give the new group a moment to replicate before adding members.
    if ($groupStatus -eq 'Created') { Start-Sleep -Seconds 5 }

    # ---- Members ----
    foreach ($email in $Emails) {
        $email = $email.Trim()
        if (-not $email) { continue }
        $memberStatus = 'Failed'
        $memberDetail = ''
        try {
            Add-DistributionGroupMember -Identity $groupName -Member $email -ErrorAction Stop
            $memberStatus = 'Added'
            Write-Log "Added '$email' to '$groupName'."
        } catch {
            $memberDetail = $_.Exception.Message
            Write-Log "Failed to add '$email': $memberDetail" -Level ERROR
        }
        $reportRows += [PSCustomObject]@{ Item = 'Member'; Name = $email; Status = $memberStatus; Detail = $memberDetail }
        Add-ResultRow -Grid $ResultsGrid -Item 'Member' -Name $email -Status $memberStatus -Detail $memberDetail
    }

    # ---- Application Access Policy ----
    $policyStatus = 'Failed'
    $policyDetail = ''
    try {
        New-ApplicationAccessPolicy -AppId $EntraAppId -PolicyScopeGroupId $groupName -AccessRight RestrictAccess -Description $policyName -ErrorAction Stop | Out-Null
        $policyStatus = 'Created'
        Write-Log "Created Application Access Policy '$policyName' for AppId '$EntraAppId', scoped to '$groupName'."
    } catch {
        $policyDetail = $_.Exception.Message
        Write-Log "Failed to create Application Access Policy: $policyDetail" -Level ERROR
    }
    $reportRows += [PSCustomObject]@{ Item = 'Policy'; Name = $policyName; Status = $policyStatus; Detail = $policyDetail }
    Add-ResultRow -Grid $ResultsGrid -Item 'Policy' -Name $policyName -Status $policyStatus -Detail $policyDetail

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
$form.Text            = 'Create Service Principal Access'
$form.Size            = New-Object System.Drawing.Size(760, 640)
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
$hdrTitle.Text      = 'Create Service Principal Access'
$hdrTitle.Font      = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
$hdrTitle.ForeColor = [System.Drawing.Color]::White
$hdrTitle.Location  = New-Object System.Drawing.Point(18, 8)
$hdrTitle.Size      = New-Object System.Drawing.Size(600, 26)
$hdrTitle.BackColor = [System.Drawing.Color]::Transparent
$header.Controls.Add($hdrTitle)

$hdrSub           = New-Object System.Windows.Forms.Label
$hdrSub.Text      = 'Creates the group, adds members, and creates the Application Access Policy.'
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

# Entra Application ID
$appLbl           = New-Object System.Windows.Forms.Label
$appLbl.Text      = 'Entra Application ID'
$appLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$appLbl.ForeColor = $BrandTextDark
$appLbl.Location  = New-Object System.Drawing.Point(20, 128)
$appLbl.Size      = New-Object System.Drawing.Size(400, 16)
$form.Controls.Add($appLbl)

$appBox          = New-Object System.Windows.Forms.TextBox
$appBox.Location = New-Object System.Drawing.Point(20, 146)
$appBox.Size     = New-Object System.Drawing.Size(700, 24)
$appBox.Font     = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($appBox)

# Auto-generated name preview
$previewLbl           = New-Object System.Windows.Forms.Label
$previewLbl.Text      = 'Group: (enter a Service Principal Name)     Policy: (enter a Service Principal Name)'
$previewLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Italic)
$previewLbl.ForeColor = $BrandTextMuted
$previewLbl.Location  = New-Object System.Drawing.Point(20, 178)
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

# Emails (multiline)
$emailLbl           = New-Object System.Windows.Forms.Label
$emailLbl.Text      = 'Emails (one per line)'
$emailLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$emailLbl.ForeColor = $BrandTextDark
$emailLbl.Location  = New-Object System.Drawing.Point(20, 202)
$emailLbl.Size      = New-Object System.Drawing.Size(400, 16)
$form.Controls.Add($emailLbl)

$emailBox             = New-Object System.Windows.Forms.TextBox
$emailBox.Location    = New-Object System.Drawing.Point(20, 220)
$emailBox.Size        = New-Object System.Drawing.Size(700, 110)
$emailBox.Multiline   = $true
$emailBox.ScrollBars  = 'Vertical'
$emailBox.Font        = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($emailBox)

# Results grid
$grid                       = New-Object System.Windows.Forms.DataGridView
$grid.Location              = New-Object System.Drawing.Point(20, 342)
$grid.Size                  = New-Object System.Drawing.Size(700, 190)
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
$statusLbl.Location  = New-Object System.Drawing.Point(20, 542)
$statusLbl.Size      = New-Object System.Drawing.Size(540, 22)
$statusLbl.ForeColor = $BrandTextMuted
$statusLbl.Font      = New-Object System.Drawing.Font('Segoe UI', 9)
$form.Controls.Add($statusLbl)

# Create button
$createBtn           = New-Object System.Windows.Forms.Button
$createBtn.Text      = 'Create'
$createBtn.Size      = New-Object System.Drawing.Size(140, 36)
$createBtn.Location  = New-Object System.Drawing.Point(580, 536)
$createBtn.BackColor = $BrandBlue
$createBtn.ForeColor = [System.Drawing.Color]::White
$createBtn.FlatStyle = 'Flat'
$createBtn.FlatAppearance.BorderSize = 0
$createBtn.Font      = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$createBtn.Add_Click({
    $spName = $spBox.Text.Trim()
    $appId  = $appBox.Text.Trim()
    $emails = $emailBox.Lines

    if (-not $spName) {
        [System.Windows.Forms.MessageBox]::Show('Service Principal Name is required.', 'Missing Input', 'OK', 'Warning') | Out-Null
        return
    }
    if (-not $appId) {
        [System.Windows.Forms.MessageBox]::Show('Entra Application ID is required.', 'Missing Input', 'OK', 'Warning') | Out-Null
        return
    }
    if (-not ($emails | Where-Object { $_.Trim() })) {
        [System.Windows.Forms.MessageBox]::Show('At least one email is required.', 'Missing Input', 'OK', 'Warning') | Out-Null
        return
    }

    $createBtn.Enabled = $false
    $statusLbl.Text = 'Working...'
    $form.Refresh()
    try {
        Invoke-CreateAAP -ServicePrincipalName $spName -EntraAppId $appId -Emails $emails -ResultsGrid $grid -StatusLabel $statusLbl
    } catch {
        Write-Log "Unhandled error: $($_.Exception.Message)" -Level ERROR
        [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Error', 'OK', 'Error') | Out-Null
    } finally {
        $createBtn.Enabled = $true
    }
})
$form.Controls.Add($createBtn)

[void]$form.ShowDialog()
$form.Dispose()

# ---------------------------------------------------------------------------
# CLEANUP
# ---------------------------------------------------------------------------
if (Get-ConnectionInformation -ErrorAction SilentlyContinue) {
    Disconnect-ExchangeOnline -Confirm:$false | Out-Null
    Write-Log "Disconnected from Exchange Online."
}
