using Contoso.Inventory.Core;
using Xunit;

public class InventoryTests
{
    [Fact]
    public void Label_uses_vendor_sdk_with_check_character()
    {
        var item = new InventoryItem("ABC", "Test", 1);
        // A=10, B=11, C=12 -> 33 -> 'X'
        Assert.Equal("*ABCX*", item.Label);
    }

    [Fact]
    public void TotalUnits_sums_quantities()
    {
        var svc = new InventoryService();
        svc.Add("A1", "One", 2);
        svc.Add("B2", "Two", 5);
        Assert.Equal(7, svc.TotalUnits);
    }

    [Fact]
    public void Negative_quantity_is_rejected() =>
        Assert.Throws<ArgumentOutOfRangeException>(() => new InventoryService().Add("X", "Bad", -1));
}
