using FotoFesta.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace FotoFesta;

/// <summary>Impostazioni, a righe come in quelle di Windows 11.</summary>
internal sealed partial class SettingsPage : ScrollPage
{
    private readonly Library library;

    public SettingsPage(Library library)
    {
        this.library = library;
        var settings = library.Settings;
        var version = typeof(App).Assembly.GetName().Version;
        Body = new StackPanel
        {
            Spacing = 4,
            MaxWidth = 1000,
            Padding = new Thickness(36, 20, 36, 36),
            Children =
            {
                Ui.Text(App.Text["settings"], 28, strong: true),
                Header(App.Text["settings.slideshow"]),
                Choice("\uE916", App.Text["settings.interval"], AppSettings.Intervals, seconds => App.Text["settings.seconds", seconds], settings.IntervalSeconds, (s, value) => s with { IntervalSeconds = value }),
                Switch("\uE8B1", App.Text["settings.shuffle"], App.Text["settings.shuffle_body"], settings.Shuffle, (s, on) => s with { Shuffle = on }),
                Switch("\uE8A3", App.Text["settings.motion"], App.Text["settings.motion_body"], settings.Motion, (s, on) => s with { Motion = on }),
                Choice("\uE91B", App.Text["settings.fit"], Enum.GetValues<FitMode>(), FitName, settings.Fit, (s, value) => s with { Fit = value }),
                Switch("\uE714", App.Text["settings.videos"], null, settings.Videos, (s, on) => s with { Videos = on }),
                Switch("\uE767", App.Text["settings.sound"], null, settings.VideoSound, (s, on) => s with { VideoSound = on }),
                Switch("\uE823", App.Text["settings.clock"], null, settings.Clock, (s, on) => s with { Clock = on }),
                Header(App.Text["settings.look"]),
                Choice("\uE790", App.Text["settings.theme"], Enum.GetValues<AppTheme>(), ThemeName, settings.Theme, (s, value) => s with { Theme = value }),
                Ui.Text($"FotoFesta {version?.ToString(3)}", 12, opacity: 0.7),
            },
        };
    }

    private static string FitName(FitMode fit) => fit switch
    {
        FitMode.Contain => App.Text["settings.fit_contain"],
        FitMode.Crop => App.Text["settings.fit_crop"],
        _ => App.Text["settings.fit_blur"],
    };

    private static string ThemeName(AppTheme theme) => theme switch
    {
        AppTheme.Light => App.Text["settings.theme_light"],
        AppTheme.Dark => App.Text["settings.theme_dark"],
        _ => App.Text["settings.theme_system"],
    };

    private static TextBlock Header(string text)
    {
        var header = Ui.Text(text, 14, strong: true);
        header.Margin = new Thickness(0, 22, 0, 4);
        return header;
    }

    private Border Switch(string glyph, string title, string? body, bool on, Func<AppSettings, bool, AppSettings> change)
    {
        // Senza "Attivato" accanto: la larghezza fissa del controllo lo staccherebbe dal bordo.
        var toggle = new ToggleSwitch { IsOn = on, OnContent = "", OffContent = "", MinWidth = 0 };
        AutomationProperties.SetName(toggle, title);
        toggle.Toggled += (_, _) => library.Update(settings => change(settings, toggle.IsOn));
        return Row(glyph, title, body, toggle);
    }

    private Border Choice<T>(string glyph, string title, IReadOnlyList<T> values, Func<T, string> name, T current, Func<AppSettings, T, AppSettings> change)
    {
        var box = new ComboBox { MinWidth = 170, ItemsSource = values.Select(value => (object)name(value)).ToList(), SelectedIndex = values.ToList().IndexOf(current) };
        AutomationProperties.SetName(box, title);
        box.SelectionChanged += (_, _) =>
        {
            if (box.SelectedIndex >= 0) library.Update(settings => change(settings, values[box.SelectedIndex]));
        };
        return Row(glyph, title, null, box);
    }

    /// <summary>Una riga: icona, nome con spiegazione e, a destra, il controllo.</summary>
    public static Border Row(string glyph, string title, string? body, FrameworkElement control)
    {
        var texts = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        texts.Children.Add(Ui.Text(title));
        if (body != null) texts.Children.Add(Ui.Text(body, 12, opacity: 0.7));
        control.VerticalAlignment = VerticalAlignment.Center;
        var grid = new Grid { ColumnSpacing = 18 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        FrameworkElement[] cells = [Ui.Icon(glyph, 18), texts, control];
        for (var column = 0; column < cells.Length; column++)
        {
            Grid.SetColumn(cells[column], column);
            grid.Children.Add(cells[column]);
        }
        return new Border { Child = grid, MinHeight = 64, Padding = new Thickness(18, 10, 18, 10), CornerRadius = new CornerRadius(4), BorderThickness = new Thickness(1) }
            .Themed((row, brush) =>
            {
                row.Background = brush("CardBackgroundFillColorDefaultBrush");
                row.BorderBrush = brush("CardStrokeColorDefaultBrush");
            });
    }
}
