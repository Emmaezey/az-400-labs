import pytest

from inventory.core import Inventory, Item, OutOfStockError, discount


def make_inv():
    inv = Inventory()
    inv.add(Item("A1", "Widget", 2.50, 10))
    inv.add(Item("B2", "Gadget", 10.00, 3))
    return inv


def test_add_merges_quantity():
    inv = make_inv()
    inv.add(Item("A1", "Widget", 2.50, 5))
    assert inv.get("A1").quantity == 15


@pytest.mark.parametrize("price,qty", [(-1, 1), (1, -1)])
def test_add_rejects_negative(price, qty):
    with pytest.raises(ValueError):
        Inventory().add(Item("X", "Bad", price, qty))


def test_remove_stock():
    inv = make_inv()
    assert inv.remove_stock("B2", 2).quantity == 1
    with pytest.raises(OutOfStockError):
        inv.remove_stock("B2", 5)
    with pytest.raises(KeyError):
        inv.remove_stock("ZZ", 1)


def test_total_value_and_sorting():
    inv = make_inv()
    assert inv.total_value() == 55.0
    assert [i.sku for i in inv.all()] == ["A1", "B2"]


@pytest.mark.parametrize("pct,expected", [(10, 90.0), (-5, 100.0), (150, 0.0)])
def test_discount(pct, expected):
    assert discount(100, pct) == expected
