"""Contoso inventory API: the sample service for the Project2 fork lab."""
from flask import Flask, jsonify

app = Flask(__name__)

INVENTORY = {"widgets": 12, "gadgets": 7}


@app.get("/health")
def health():
    return jsonify(status="ok")


@app.get("/api/items")
def items():
    return jsonify(INVENTORY)


@app.get("/api/items/<name>")
def item(name):
    if name not in INVENTORY:
        return jsonify(error=f"{name} not found"), 404
    return jsonify(name=name, quantity=INVENTORY[name])


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
