# Changelog

All notable changes to this project are documented in this file.
Format based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [0.1.0] - 2026-08-28

### Added
- `AAP-Manager.ps1` launcher GUI (MSP Daily card-launcher format) with Create/Remove actions.
- `Modules\Create-AAP.ps1`: creates a mail-enabled security group, adds members from a multiline
  email list with a per-line success/fail report, and creates the scoped Application Access
  Policy (`AccessRight = RestrictAccess`).
- `Modules\Remove-AAP.ps1`: finds and removes the Application Access Policy and security group
  for a Service Principal, with a separate confirmation dialog before each deletion.
- Per-run logging and CSV reporting to `C:\Logging\AAP Manager\`.
