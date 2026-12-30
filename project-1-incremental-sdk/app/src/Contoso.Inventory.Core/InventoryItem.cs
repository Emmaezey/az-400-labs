using Fabrikam.Barcode;

namespace Contoso.Inventory.Core;

public sealed record InventoryItem(string Sku, string Name, int Quantity)
{
    public string Label => BarcodeEncoder.Encode(Sku);
}
