"""Flask HTTP layer over the Inventory."""

from flask import Flask, jsonify, request

from .core import Inventory, Item, OutOfStockError

inventory = Inventory()


def create_app() -> Flask:
    app = Flask(__name__)

    @app.get("/health")
    def health():
        return {"status": "ok"}

    @app.get("/items")
    def list_items():
        return jsonify([i.__dict__ for i in inventory.all()])

    @app.post("/items")
    def add_item():
        body = request.get_json(force=True)
        try:
            item = Item(body["sku"], body["name"], float(body["price"]), int(body["quantity"]))
            inventory.add(item)
        except (KeyError, ValueError) as exc:
            return {"error": str(exc)}, 400
        return item.__dict__, 201

    @app.post("/items/<sku>/sell")
    def sell(sku: str):
        qty = int(request.args.get("qty", 1))
        try:
            item = inventory.remove_stock(sku, qty)
        except KeyError:
            return {"error": "not found"}, 404
        except OutOfStockError as exc:
            return {"error": str(exc)}, 409
        return item.__dict__

    return app


if __name__ == "__main__":  # pragma: no cover
    create_app().run(host="0.0.0.0", port=8080)
