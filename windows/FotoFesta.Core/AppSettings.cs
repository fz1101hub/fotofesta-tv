using System.Text.Json;
using System.Text.Json.Serialization;

namespace FotoFesta.Core;

/// <summary>Che cosa si vede intorno a una foto con un'altra forma rispetto allo schermo.</summary>
public enum FitMode { Blur, Contain, Crop }

public enum AppTheme { System, Light, Dark }

public sealed record AppSettings
{
    /// <summary>Cartelle scelte; null al primo avvio, quando si guarda in Immagini.</summary>
    public List<string>? Folders { get; init; }
    /// <summary>Album in uso; null per tutte le foto.</summary>
    public string? Album { get; init; }
    public int IntervalSeconds { get; init; } = 8;
    public bool Shuffle { get; init; }
    public bool Motion { get; init; } = true;
    public FitMode Fit { get; init; } = FitMode.Blur;
    public bool Videos { get; init; } = true;
    public bool VideoSound { get; init; }
    public bool Clock { get; init; }
    public AppTheme Theme { get; init; } = AppTheme.System;

    public static readonly int[] Intervals = [3, 5, 8, 12, 20, 30, 60];

    /// <summary>Valori sempre validi, anche se il file è stato modificato a mano o da una versione diversa.</summary>
    public AppSettings Checked() => this with
    {
        IntervalSeconds = Intervals.MinBy(value => Math.Abs(value - (long)IntervalSeconds)),
        Fit = Enum.IsDefined(Fit) ? Fit : FitMode.Blur,
        Theme = Enum.IsDefined(Theme) ? Theme : AppTheme.System,
        Folders = Folders?.Where(folder => !string.IsNullOrWhiteSpace(folder)).Distinct(MediaLibrary.PathComparer).ToList(),
    };
}

/// <summary>Le impostazioni in un file: se è rovinato si riparte da quelle iniziali.</summary>
public sealed class SettingsStore(string file)
{
    private static readonly JsonSerializerOptions Options = new() { WriteIndented = true, Converters = { new JsonStringEnumConverter() } };

    public AppSettings Load()
    {
        try { return (JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(file), Options) ?? new AppSettings()).Checked(); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException) { return new AppSettings(); }
    }

    /// <summary>Prima un file a parte, poi lo scambio: un'interruzione non lascia le impostazioni a metà.</summary>
    public bool Save(AppSettings settings)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(file))!);
            var temporary = file + ".tmp";
            File.WriteAllText(temporary, JsonSerializer.Serialize(settings, Options));
            File.Move(temporary, file, overwrite: true);
            return true;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { return false; }
    }
}
