using Contoso.Inventory.Core;

var inventory = new InventoryService();
inventory.Add("WIDGET-001", "Blue widget", 12);
inventory.Add("GADGET-042", "Red gadget", 3);

Console.WriteLine($"Contoso Inventory (Fabrikam Barcode SDK v{LabelingInfo.BarcodeSdkVersion})");
foreach (var item in inventory.Items)
    Console.WriteLine($"  {item.Sku,-12} {item.Name,-12} x{item.Quantity,-3} label={item.Label}");
Console.WriteLine($"Total units: {inventory.TotalUnits}");
