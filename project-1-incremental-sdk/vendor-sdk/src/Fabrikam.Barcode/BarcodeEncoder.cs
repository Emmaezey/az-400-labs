using System;

namespace Fabrikam.Barcode;

/// <summary>
/// Fictional vendor API. Produces a Code39-style payload with a mod-43 check character.
/// </summary>
public static class BarcodeEncoder
{
    private const string Alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%";

    public static string SdkVersion =>
        typeof(BarcodeEncoder).Assembly.GetName().Version?.ToString() ?? "unknown";

    public static string Encode(string value)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(value);
        var upper = value.ToUpperInvariant();
        var sum = 0;
        foreach (var c in upper)
        {
            var idx = Alphabet.IndexOf(c);
            if (idx < 0)
                throw new ArgumentException($"Character '{c}' is not encodable.", nameof(value));
            sum += idx;
        }
        return $"*{upper}{Alphabet[sum % 43]}*";
    }
}
