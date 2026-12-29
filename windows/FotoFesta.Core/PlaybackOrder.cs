namespace FotoFesta.Core;

/// <summary>
/// Ordine dello slideshow, come nelle app per TV e Mac. In ordine casuale ogni foto compare una volta per
/// giro, "Precedente" torna a quella vista prima e a fine giro si rimescola senza ripetere subito l'ultima.
/// </summary>
public sealed class PlaybackOrder(Random? random = null)
{
    private readonly Random random = random ?? Random.Shared;
    private int[] order = [];
    private bool shuffle;
    private int? lastOfPreviousCycle;

    public void Reset(int count, bool shuffle, int current = 0)
    {
        this.shuffle = shuffle;
        lastOfPreviousCycle = null;
        order = [.. Enumerable.Range(0, Math.Max(count, 0))];
        if (!shuffle || count < 2) return;
        random.Shuffle(order);
        // Il giro comincia dalla foto già sullo schermo.
        Swap(0, Array.IndexOf(order, Math.Clamp(current, 0, count - 1)));
    }

    public int Next(int current)
    {
        if (order.Length == 0) return 0;
        var position = Array.IndexOf(order, current);
        if (position + 1 < order.Length) return order[position + 1];
        if (shuffle && order.Length > 1)
        {
            lastOfPreviousCycle = current;
            random.Shuffle(order);
            if (order[0] == current) Swap(0, order.Length - 1);
        }
        return order[0];
    }

    public int Previous(int current)
    {
        if (order.Length == 0) return 0;
        var position = Array.IndexOf(order, current);
        if (position > 0) return order[position - 1];
        // Dalla prima foto di un giro nuovo si torna all'ultima di quello prima.
        return shuffle && lastOfPreviousCycle is { } last ? last : order[^1];
    }

    private void Swap(int a, int b) => (order[a], order[b]) = (order[b], order[a]);
}

/// <summary>
/// Movimento lento su una foto per tutta la sua permanenza, uguale a ogni passaggio e sempre entro il
/// margine creato dallo zoom: i bordi della foto non entrano mai nell'inquadratura.
/// </summary>
/// <param name="DirectionX">Verso dello spostamento: -1, 0 o 1.</param>
public readonly record struct KenBurnsMotion(double StartScale, double EndScale, double DirectionX, double DirectionY)
{
    public const double MaxZoom = 1.10;
    private const double PanShare = 0.8;

    /// <summary>Spostamento come frazione della larghezza (o dell'altezza) con uno zoom.</summary>
    public static double Offset(double direction, double scale) => direction * PanShare * (scale - 1) / 2;

    public static KenBurnsMotion For(string id)
    {
        // FNV-1a: a differenza di GetHashCode è uguale a ogni avvio.
        var hash = 0xcbf2_9ce4_8422_2325;
        foreach (var value in System.Text.Encoding.UTF8.GetBytes(id)) hash = unchecked((hash ^ value) * 0x0000_0100_0000_01b3);
        var zoomIn = hash % 2 == 0;
        return new KenBurnsMotion(zoomIn ? 1 : MaxZoom, zoomIn ? MaxZoom : 1, hash / 2 % 2 == 0 ? 1 : -1, (double)(hash / 4 % 3) - 1);
    }
}
