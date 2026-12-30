"""Business logic: pure functions so they are easy to unit test."""

from dataclasses import dataclass


class OutOfStockError(Exception):
    """Raised when a request asks for more units than are available."""


@dataclass
class Item:
    sku: str
    name: str
    price: float
    quantity: int


class Inventory:
    def __init__(self) -> None:
        self._items: dict[str, Item] = {}

    def add(self, item: Item) -> None:
        if item.price < 0:
            raise ValueError("price must not be negative")
        if item.quantity < 0:
            raise ValueError("quantity must not be negative")
        existing = self._items.get(item.sku)
        if existing:
            existing.quantity += item.quantity
        else:
            self._items[item.sku] = item

    def get(self, sku: str) -> Item | None:
        return self._items.get(sku)

    def all(self) -> list[Item]:
        return sorted(self._items.values(), key=lambda i: i.sku)

    def remove_stock(self, sku: str, quantity: int) -> Item:
        item = self._items.get(sku)
        if item is None:
            raise KeyError(sku)
        if quantity > item.quantity:
            raise OutOfStockError(f"only {item.quantity} of {sku} left")
        item.quantity -= quantity
        return item

    def total_value(self) -> float:
        return round(sum(i.price * i.quantity for i in self._items.values()), 2)


def discount(price: float, percent: float) -> float:
    """Apply a percentage discount, clamped to 0..100."""
    percent = max(0.0, min(100.0, percent))
    return round(price * (1 - percent / 100), 2)
