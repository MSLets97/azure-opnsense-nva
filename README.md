# Network Security Hybrid Lab

A production-style security lab built in phases, documented as real engineering case studies at
[security-portfolio-seven.vercel.app/labs](https://security-portfolio-seven.vercel.app/labs).

The lab currently runs entirely on Microsoft Azure. It is named "hybrid" because the roadmap extends
it with an on-premises Hyper-V environment (OPNsense, Wazuh, Kali Linux, vulnerable targets) that
mirrors the cloud architecture using open-source tooling — see [Roadmap](#roadmap) below.

## What's in this repo

This repo is the Terraform/IaC for the **Azure side** of the lab — an OPNsense Network Virtual
Appliance (NVA) protecting a segmented VNet, with a full logging pipeline into Microsoft Sentinel.

```
main.tf        All Azure resources (networking, OPNsense VM, log forwarder, Sentinel, client/workload VMs)
variables.tf   Input variables (admin_password is NOT set here — passed via TF_VAR_admin_password)
outputs.tf     Public IP, forwarder private IP, Sentinel workspace ID, IPS mode
scripts/       Python template for Suricata IPS configuration via the OPNsense REST API
```

## Architecture (Azure — built)

```
Internet
  └─ Azure NSG (WAN) — allow only what's needed
       └─ OPNsense NVA (FreeBSD) — dual-homed WAN/LAN, Suricata IPS, Zenarmor NGF
            ├─ snet-mgmt    — Log Forwarder VM (rsyslog + Azure Monitor Agent)
            ├─ snet-workload — Ubuntu 24.04 (simulated production server)
            └─ snet-client   — Windows Server 2025 (simulated workstation)
                 ↓
            Microsoft Sentinel (Syslog + AzureNetworkAnalytics_CL tables, KQL hunting)
```

- **Network**: 10.40.0.0/16, four subnets (WAN, MGMT, workload, client), User-Defined Routes force
  all workload/client traffic through OPNsense.
- **Perimeter**: OPNsense NVA, WireGuard VPN for management (no SSH/RDP exposed on WAN).
- **Detection**: Suricata IPS (ET Open ruleset) + Zenarmor next-gen firewall plugin.
- **Visibility**: OPNsense filterlog → syslog-ng → Log Forwarder VM → Azure Monitor Agent →
  Microsoft Sentinel. Azure VNet Flow Logs → Traffic Analytics for NSG-level visibility.

Full build narrative, challenges hit, and fixes are documented per-phase on the
[portfolio site](https://security-portfolio-seven.vercel.app/labs).

## Running it

```bash
terraform init
export TF_VAR_admin_password="<a strong password>"
terraform apply
```

State files, `tfplan`, and `.tfvars` overrides are gitignored — never commit secrets.

## Roadmap

| Phase | Status |
|---|---|
| 1 — Perimeter Security & Network Architecture | Completed |
| 2 — Security Visibility & SIEM | Completed |
| 3 — Threat Detection & IDS/IPS | In Progress |
| 4 — Hybrid Architecture (on-prem Hyper-V: OPNsense, Wazuh, Kali Linux, vulnerable targets) | Planned |
| 5 — DMZ & Honeypot | Planned |
| 6 — Attack Simulation & Threat Hunting | Planned |
| 7 — Incident Response Automation | Planned |
| 8 — Vulnerability Management | Planned |
| 9 — Identity & Zero Trust | Planned |
| 10 — Compliance & Hardening | Planned |

Phase 4 onward will live in this same repo under an `on-prem/` directory once built, so the whole
hybrid lab — cloud and on-premises — stays in one place.
