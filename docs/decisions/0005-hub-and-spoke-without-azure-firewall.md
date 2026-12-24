# 0005 · Hub-and-spoke network, without Azure Firewall in the lab

Status: accepted
Date: 2026-12-24

## Context

The app needs a network to run in, and the network layout is hard to change later, because addresses, peerings and firewall rules all depend on it. I wanted the layout a real company would use, so the project shows I understand it, but I'm paying for this from student credit.

## Decision

A **hub-and-spoke** layout per environment:

| Network | Dev | Prod | Purpose |
|---|---|---|---|
| Hub `vnet-hub-<env>` | 10.0.0.0/16 | 10.10.0.0/16 | Shared services (subnet `snet-shared`) |
| Spoke `vnet-spoke-app-<env>` | 10.1.0.0/16 | 10.11.0.0/16 | The app (subnet `snet-apps`, /27, delegated to Container Apps) |

- The hub and spoke are **peered in both directions**. Peering isn't two-way automatically, so each side needs its own. Both show *Connected* and *Fully Synchronized*.
- No two ranges overlap, inside an environment or between dev and prod, so they could be connected later without renumbering.
- Each subnet has an **NSG with default deny from the internet**. The app subnet allows only HTTPS (443) in, at priority 100, and everything else from the internet hits a deny rule at priority 4000.
- **No Azure Firewall, VPN gateway or Bastion in the hub.** Azure Firewall alone costs several hundred euros a month, which would use up my credit in a couple of weeks. The hub is empty but ready for them.

## Rejected options

- **One flat network:** cheapest and simplest, but it doesn't show how companies separate shared services from workloads, and adding a hub later means moving things.
- **Full hub with Azure Firewall and forced tunnelling:** the "proper" production design, but far too expensive for a lab.
- **Azure Virtual WAN:** Microsoft-managed hubs, worth it with many regions and branches. Overkill for one app.

## Consequences

- Traffic between hub and spoke stays on Microsoft's network and never touches the internet.
- Without a firewall, spoke traffic to the internet isn't inspected. NSGs filter by address and port, but they can't do URL filtering or threat intelligence.
- I proved the setup from the CLI and the portal: both peerings connected, and NSG rules in the right order (see `docs/screenshots/07-*`).
- **In production** I'd add Azure Firewall (or a third-party appliance) in the hub, route the spoke's outbound traffic through it with a route table, add Bastion for admin access instead of public IPs, and probably use Azure Virtual Network Manager to manage NSG rules centrally.
