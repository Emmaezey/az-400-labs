namespace Contoso.Inventory.Core;

public sealed class InventoryService
{
    private readonly List<InventoryItem> _items = [];

    public IReadOnlyList<InventoryItem> Items => _items;

    public void Add(string sku, string name, int quantity)
    {
        if (quantity < 0) throw new ArgumentOutOfRangeException(nameof(quantity));
        _items.Add(new InventoryItem(sku, name, quantity));
    }

    public int TotalUnits => _items.Sum(i => i.Quantity);
}

public static class LabelingInfo
{
    /// <summary>Version of the third-party SDK this build was compiled against.</summary>
    public static string BarcodeSdkVersion => Fabrikam.Barcode.BarcodeEncoder.SdkVersion;
}
