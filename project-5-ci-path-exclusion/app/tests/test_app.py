from app import app


def test_index():
    client = app.test_client()
    res = client.get("/")
    assert res.status_code == 200
    assert res.get_json()["service"] == "project5-api"


def test_health():
    assert app.test_client().get("/health").get_json() == {"status": "ok"}
