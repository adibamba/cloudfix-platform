# 0007 · Run the app on Azure Container Apps, not App Service or AKS

Status: accepted
Date: 2026-12-25

## Context

The landing zone needed a real workload on top of it, so I could prove the network, identity and Key Vault pieces work together. The app is a small Python API in a container. I'm paying from student credit, so it should cost close to nothing when nobody is using it, and I don't want to manage servers or a cluster.

## Decision

Run it on **Azure Container Apps** (Consumption profile), in the spoke's `snet-apps` subnet:

- **Scales to zero** (`min_replicas = 0`, `max_replicas = 1`): when idle, no replica runs and I pay almost nothing.
- **Its own user-assigned managed identity** with read access to this one Key Vault. Container Apps fetches the secret `demo-api-key` with that identity, so the value never appears in code, the pipeline or the app's Terraform.
- **Single revision mode**: each new image creates a new revision and the old one is switched off. A liveness probe on `/health` restarts the container if it stops answering.
- A metric alert fires on HTTP 5xx errors.

## Rejected options

- **App Service:** simple and mature, but a plan bills all the time even when idle, and running a container there is less natural than on a container platform.
- **AKS (Kubernetes):** the most flexible, but you manage node pools, upgrades and a lot of YAML, and the nodes cost money 24/7. Far too much for one small API.
- **Azure Container Instances:** cheap and simple, but no built-in HTTPS ingress, revisions or scale to zero.

## Consequences

- The first request after a quiet period is slower (a cold start), which is fine for a lab.
- Container Apps creates its own resource group, `rg-cloudfix-aca-infra-dev`, for its networking. I don't manage it; Terraform removes it with the environment.
- That managed resource group needs a public IP, which is why my "deny public IP" policy is scoped to `rg-cloudfix-dev` and not the whole subscription.
- I proved it end to end: locally `/info` showed `environment: local, secret_loaded: False`; in Azure it showed `environment: dev, secret_loaded: True` (`docs/screenshots/10-local-app.png`, `11-info-azure.png`).
- **In production** I'd use a dedicated workload profile or at least `min_replicas = 1` to avoid cold starts, private ingress behind Front Door or Application Gateway with a WAF, and pull images from a private Azure Container Registry with the app's identity.
