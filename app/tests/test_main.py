from fastapi.testclient import TestClient

from src.main import APP_VERSION, app

client = TestClient(app)


def test_health_returns_ok():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_info_reports_version():
    body = client.get("/info").json()
    assert body["version"] == APP_VERSION
    assert body["service"] == "cloudfix-api"


def test_info_never_returns_the_secret(monkeypatch):
    monkeypatch.setenv("DEMO_API_KEY", "super-secret-value")
    response = client.get("/info")
    assert response.json()["secret_loaded"] is True
    assert "super-secret-value" not in response.text
