using System.Globalization;
using System.Reflection;
using System.Text.Json;

namespace FotoFesta.Core;

/// <summary>I testi dell'app, uno per lingua in Strings: quella di Windows se c'è, altrimenti inglese.</summary>
public sealed class Texts
{
    public static readonly string[] Languages = ["it", "en", "fr", "es", "de"];

    private readonly Dictionary<string, string> texts;
    public string Language { get; }
    public CultureInfo Culture { get; }

    public Texts(CultureInfo culture)
    {
        Language = Languages.Contains(culture.TwoLetterISOLanguageName) ? culture.TwoLetterISOLanguageName : "en";
        Culture = culture;
        texts = Read(Language);
    }

    public IEnumerable<string> Keys => texts.Keys;

    /// <summary>Un testo con i suoi valori; una chiave sbagliata si vede com'è, senza fermare l'app.</summary>
    public string this[string key, params object[] values]
    {
        get
        {
            var text = texts.GetValueOrDefault(key, key);
            return values.Length == 0 ? text : string.Format(Culture, text, values);
        }
    }

    /// <summary>"1 foto", "2 foto": al singolare anche lo zero del francese.</summary>
    public string Count(string key, int count) => this[key + (count == 1 || (count == 0 && Language == "fr") ? ".one" : ".other"), count];

    private static Dictionary<string, string> Read(string language)
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(language + ".json")!;
        return JsonSerializer.Deserialize<Dictionary<string, string>>(stream)!;
    }
}
