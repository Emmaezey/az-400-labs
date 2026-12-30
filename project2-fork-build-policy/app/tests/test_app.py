import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app import app  # noqa: E402


def client():
    return app.test_client()


def test_health():
    r = client().get("/health")
    assert r.status_code == 200
    assert r.get_json() == {"status": "ok"}


def test_list_items():
    r = client().get("/api/items")
    assert r.status_code == 200
    assert "widgets" in r.get_json()


def test_missing_item_returns_404():
    r = client().get("/api/items/sprockets")
    assert r.status_code == 404
