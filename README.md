# AAP Manager

A PowerShell + .NET (Windows Forms) GUI tool for creating and removing Exchange Online
Application Access Policies, and the mail-enabled security groups that scope them, for Service
Principals (Entra app registrations).

## What it does

- **Create Service Principal Access** — given a Service Principal Name, an Entra Application ID,
  and a list of mailbox emails, it creates a mail-enabled security group, adds the listed
  mailboxes as members (reporting success/failure per email), and creates an Application Access
  Policy restricting that app to only those mailboxes.
- **Remove Service Principal Access** — given just the Service Principal Name, it finds and
  removes the matching Application Access Policy and security group, confirming each deletion
  individually before it happens.

## Requirements

- Windows PowerShell 5.1+ (or PowerShell 7 / `pwsh`).
- [ExchangeOnlineManagement](https://www.powershellgallery.com/packages/ExchangeOnlineManagement)
  module — the tool will offer to install it for the current user if it's missing.
- An Exchange Online admin account with permission to manage distribution groups and application
  access policies. Sign-in is interactive (a browser/MFA prompt), no credentials are stored.

## Usage

1. Run `AAP-Manager.ps1` to open the launcher.
2. Click **Run** on the action you need. Each action opens its own window and connects to
   Exchange Online on demand.
3. Fill in the fields and click **Create** or **Remove**. Results appear in a color-coded grid
   (green = success, red = failure) and are written to a CSV report.

Naming convention (fixed, not user-editable):
- Group: `<ServicePrincipalName>_AccessPolicyGroup`
- Policy: `<ServicePrincipalName>_ApplicationAccessPolicy`

## Logs and reports

Every run writes a timestamped log and a CSV report to:

```
C:\Logging\AAP Manager\<ComputerName>_<yyyyMMdd_HHmmss>_<Create-AAP|Remove-AAP>.log
C:\Logging\AAP Manager\<ComputerName>_<yyyyMMdd_HHmmss>_<Create-AAP|Remove-AAP>-Report.csv
```

## Project files

- `AAP-Manager.ps1` — launcher GUI.
- `Modules\Create-AAP.ps1` — create module (self-contained, own GUI).
- `Modules\Remove-AAP.ps1` — remove module (self-contained, own GUI).
- `ARCHITECTURE.md` — component/data-flow reference.
- `PROJECT_STATE.md` — current status and open items.
- `CHANGELOG.md` — version history.
