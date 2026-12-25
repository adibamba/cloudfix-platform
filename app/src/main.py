"""CloudFix API: a deliberately small service. The point of the project is how it is delivered."""

import os

from fastapi import FastAPI

APP_VERSION = "0.1.0"  # change this in a pull request to watch a new revision go live (Step 11)

app = FastAPI(title="CloudFix API", version=APP_VERSION)


@app.get("/health")
def health() -> dict:
    """Liveness check used by Container Apps."""
    return {"status": "ok"}


@app.get("/info")
def info() -> dict:
    """Version and environment. Reports whether the Key Vault secret arrived, never its value."""
    return {
        "service": "cloudfix-api",
        "version": APP_VERSION,
        "environment": os.getenv("APP_ENV", "local"),
        "secret_loaded": bool(os.getenv("DEMO_API_KEY")),
    }

# first image
