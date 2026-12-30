import pytest

from inventory import api
from inventory.core import Inventory


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setattr(api, "inventory", Inventory())
    return api.create_app().test_client()


def test_health(client):
    assert client.get("/health").json == {"status": "ok"}


def test_add_list_sell(client):
    r = client.post("/items", json={"sku": "A1", "name": "Widget", "price": 2, "quantity": 3})
    assert r.status_code == 201
    assert len(client.get("/items").json) == 1
    assert client.post("/items/A1/sell?qty=2").json["quantity"] == 1
    assert client.post("/items/A1/sell?qty=5").status_code == 409
    assert client.post("/items/NOPE/sell").status_code == 404


def test_add_bad_request(client):
    assert client.post("/items", json={"sku": "A1"}).status_code == 400
