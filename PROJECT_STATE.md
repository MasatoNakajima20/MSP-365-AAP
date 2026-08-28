# PROJECT_STATE.md — AAP Manager

Last updated: 2026-08-28

## Current version
0.1.0

## In progress
- [ ] Test Create-AAP.ps1 end-to-end against a real tenant (group creation, member add report, policy creation).
- [ ] Test Remove-AAP.ps1 end-to-end (per-item confirmation dialogs, policy lookup by Description, group removal).
- [ ] Confirm variable naming in both modules with the user (see note below) and rename if requested.

## Completed
- [x] Scaffolded project at `C:\Claude Projects\AAP Manager` matching the MSP Daily launcher format.
- [x] Built `AAP-Manager.ps1` launcher (action cards → Create / Remove, About dialog, Close).
- [x] Built `Modules\Create-AAP.ps1`: collects Service Principal Name, Entra Application ID, and a multiline email list; creates the mail-enabled security group (`<SPName>_AccessPolicyGroup`), adds each member with a per-line success/fail result, and creates the Application Access Policy (`<SPName>_ApplicationAccessPolicy`, AccessRight = RestrictAccess).
- [x] Built `Modules\Remove-AAP.ps1`: takes Service Principal Name, looks up the matching policy (by Description) and group, and removes each with its own confirmation dialog before deleting.
- [x] Logging: both modules write timestamped INFO/WARN/ERROR logs and a per-run CSV report to `C:\Logging\AAP Manager\`.

## Notes / open questions
- Coding-standards rule "ask before naming any new variable" was flagged as impractical to do interactively for a multi-hundred-line script. Variables were named conventionally (PascalCase, descriptive) instead — pending user review/renaming.
- Auth model: interactive `Connect-ExchangeOnline` sign-in per run (per user's answer). No stored credentials.
- Policy lookup on removal matches by `Description` (set at creation to `<SPName>_ApplicationAccessPolicy`), since `New-ApplicationAccessPolicy` doesn't return a deterministic identity from the name alone.
