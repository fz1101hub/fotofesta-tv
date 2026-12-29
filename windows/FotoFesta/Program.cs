using System.Globalization;
using FotoFesta.Core;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Markup;
using Microsoft.UI.Xaml.XamlTypeInfo;

namespace FotoFesta;

public static class Program
{
    [STAThread]
    public static void Main()
    {
        if (App.Option("SCREENSHOT") != null)
        {
            // Nella CI ogni errore si scrive quando nasce: più tardi XAML può averlo già nascosto con un altro.
            var left = 20;
            AppDomain.CurrentDomain.FirstChanceException += (_, args) =>
            {
                if (left-- > 0) Console.Error.WriteLine($"{args.Exception.GetType()}: {args.Exception.Message}\n{Environment.StackTrace}\n");
            };
        }
        WinRT.ComWrappersSupport.InitializeComWrappers();
        Application.Start(parameters =>
        {
            SynchronizationContext.SetSynchronizationContext(new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
            new App();
        });
    }
}

/// <summary>L'app è scritta tutta in C#, senza XAML: così il codice si controlla anche fuori da Windows.</summary>
public sealed partial class App : Application, IXamlMetadataProvider
{
    private readonly XamlControlsXamlMetaDataProvider controls = new();
    private MainWindow? window;
    private string folder = "";
    private int errors;

    /// <summary>Per le schermate della CI (scripts/screenshots.ps1): che cosa mostrare, in che lingua, con quali foto.</summary>
    public static string? Option(string name) => Environment.GetEnvironmentVariable("FOTOFESTA_" + name) is { Length: > 0 } value ? value : null;

    /// <summary>I testi nella lingua di Windows.</summary>
    public static Texts Text { get; private set; } = null!;

    public App()
    {
        var culture = Option("LANGUAGE") is { } language ? CultureInfo.GetCultureInfo(language) : CultureInfo.CurrentUICulture;
        Text = new Texts(culture);
        // Anche i testi dei controlli di Windows ("Chiudi", "Apri spostamento") nella stessa lingua.
        if (Option("LANGUAGE") is not { } chosen) return;
        Microsoft.Windows.Globalization.ApplicationLanguages.PrimaryLanguageOverride = chosen;
        CultureInfo.CurrentCulture = culture;
    }

    /// <summary>Un errore imprevisto lascia una traccia accanto alle impostazioni; niente parte dal PC.</summary>
    private void Log(object? error)
    {
        // I primi errori spiegano gli altri: il file ricomincia a ogni avvio e poi si ferma.
        if (errors++ >= 10) return;
        try
        {
            Directory.CreateDirectory(folder);
            var file = Path.Combine(folder, "errore.txt");
            if (errors == 1) File.Delete(file);
            File.AppendAllText(file, $"{DateTime.Now:s}\n{error}\n");
        }
        // Un errore qui dentro richiamerebbe questo stesso metodo, senza fine.
        catch (Exception) { }
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        folder = Option("DATA") ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "FotoFesta");
        UnhandledException += (_, error) => Log(error.Exception);
        AppDomain.CurrentDomain.UnhandledException += (_, error) => Log(error.ExceptionObject);
        Resources.MergedDictionaries.Add(new XamlControlsResources());
        window = new MainWindow(new Library(new SettingsStore(Path.Combine(folder, "settings.json"))));
        window.Activate();
    }

    public IXamlType GetXamlType(Type type) => controls.GetXamlType(type);
    public IXamlType GetXamlType(string fullName) => controls.GetXamlType(fullName);
    public XmlnsDefinition[] GetXmlnsDefinitions() => controls.GetXmlnsDefinitions();
}
