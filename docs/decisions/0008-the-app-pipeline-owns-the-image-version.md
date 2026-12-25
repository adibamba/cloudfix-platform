# 0008 · The app pipeline owns the image version, Terraform owns the rest

Status: accepted
Date: 2026-12-25

## Context

Two pipelines touch the container app. `terraform-apply` creates it, and `app-ci-cd` builds a new image on every app change and rolls it out. If both set the image, they fight: the app pipeline deploys version 0.2.0, then the next Terraform apply sees a different image than the one in the code and rolls it back to the old one.

## Decision

Split the ownership clearly:

- **Terraform** creates the container app with a first image (`app_image` in `terraform.tfvars`) and owns everything else: identity, secrets, scaling, probes, ingress.
- **The app pipeline** owns the image from then on. On every merge to `main` that touches `app/`, it tests, builds, pushes `ghcr.io/adibamba/cloudfix-api:<commit sha>` and runs `az containerapp update --image`.
- Terraform is told to leave the image alone:

```hcl
lifecycle {
  ignore_changes = [template[0].container[0].image]
}
```

Each image is tagged with the **commit SHA**, so every running revision points to the exact commit that built it.

## Rejected options

- **Terraform deploys every image** (the pipeline updates a variable and runs apply): one source of truth, but every app change needs an infrastructure plan, an approval and a much slower pipeline.
- **Always use the `latest` tag:** simple, but you can't tell which code is running and you can't roll back to a known version.

## Consequences

- An app change goes live in a few minutes without touching the infrastructure pipeline. I tested it: changing `APP_VERSION` to 0.2.0 in a pull request produced a new active revision and `/info` reported 0.2.0.
- The image in the Terraform code is only where it starts, so the drift check won't flag new app versions as drift.
- Rolling back means re-running the app pipeline for an older commit, or activating an older revision.
