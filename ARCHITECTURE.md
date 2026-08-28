# ARCHITECTURE.md — AAP Manager

## Purpose
GUI tool for creating and removing Exchange Online Application Access Policies scoped to a
Service Principal (Entra app registration), via a mail-enabled security group that lists which
mailboxes the app is allowed to access.

## Components

### AAP-Manager.ps1 (launcher)
- Windows Forms shell, same pattern as `MSP Daily\MSP-DailyTools.ps1`: a blue-header form listing
  "action cards" (title, description, Run button). Each card launches a module script in
  `Modules\` as a separate `pwsh`/`powershell` process via `Start-Process`.
- Holds no business logic and no Exchange Online connection — it only launches modules.
- Two actions registered in `$script:Actions`: Create Service Principal Access, Remove Service
  Principal Access.

### Modules\Create-AAP.ps1
- Self-contained: own GUI, own Exchange Online connection, own logging. Runs independently of the
  launcher (matches how MSP Daily's modules run standalone).
- Inputs: Service Principal Name, Entra Application ID, Emails (multiline).
- Derives `GroupName = "<SPName>_AccessPolicyGroup"` and `PolicyName = "<SPName>_ApplicationAccessPolicy"`.
- Flow: connect to Exchange Online → create (or reuse) the mail-enabled security group → add each
  email as a member, recording per-line success/fail → create the Application Access Policy
  (`AccessRight = RestrictAccess`, scoped to the group) → write a CSV report and color-coded
  results grid.

### Modules\Remove-AAP.ps1
- Self-contained, same shape as Create-AAP.ps1.
- Input: Service Principal Name only — group/policy names are re-derived from it.
- Flow: connect to Exchange Online → look up the policy by `Description` (set at creation time to
  the derived policy name) and the group by name → confirm and remove each independently (two
  separate Yes/No dialogs — deletion is never batched into one confirmation) → write a CSV report.

## Data flow
```
AAP-Manager.ps1 (launcher, no logic)
      │  Start-Process
      ▼
Modules\Create-AAP.ps1  ──connects──▶  Exchange Online
      │                                    │
      │  New-DistributionGroup             │
      │  Add-DistributionGroupMember (×N)  │
      │  New-ApplicationAccessPolicy       │
      ▼                                    │
  C:\Logging\AAP Manager\*.log / *.csv ◀───┘

Modules\Remove-AAP.ps1  ──connects──▶  Exchange Online
      │  Get-ApplicationAccessPolicy (match by Description)
      │  Get-DistributionGroup
      │  [confirm] Remove-ApplicationAccessPolicy
      │  [confirm] Remove-DistributionGroup
      ▼
  C:\Logging\AAP Manager\*.log / *.csv
```

## Key design decisions
- **Naming convention is the only link between Create and Remove.** There is no persisted mapping
  file — Remove-AAP re-derives the group/policy names from the Service Principal Name the user
  types in. If a group or policy was renamed manually, Remove-AAP won't find it.
- **Policy identity isn't human-readable**, so removal matches on `Description`, which Create-AAP
  always sets to the derived policy name. Don't repurpose the Description field for anything else.
- **No stored settings/credentials.** Each module calls `Connect-ExchangeOnline` interactively if
  no session already exists in the current process, per the user's choice of interactive admin
  sign-in over app-only auth.
- **Deletion is confirmed per item**, not batched — the policy and the group each get their own
  Yes/No dialog, consistent with the standing "never delete without explicit per-item confirmation"
  guardrail.
- **Modules are standalone processes**, not functions the launcher calls directly — this mirrors
  MSP Daily's structure and means each module can be run/tested independently of the launcher.
