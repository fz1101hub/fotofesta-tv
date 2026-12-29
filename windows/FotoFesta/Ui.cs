using System.Numerics;
using System.Runtime.InteropServices;
using FotoFesta.Core;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Foundation;
using Windows.UI;
using Windows.UI.ViewManagement;

namespace FotoFesta;

/// <summary>Pezzi comuni delle schermate.</summary>
internal static class Ui
{
    private static readonly UISettings System = new();

    /// <summary>Falso se in Windows gli effetti di animazione sono spenti.</summary>
    public static bool Animations => System.AnimationsEnabled;

    public static readonly FontFamily Display = new("Segoe UI Variable Display, Segoe UI");

    public static SolidColorBrush Brush(byte alpha, byte red, byte green, byte blue) => new(Color.FromArgb(alpha, red, green, blue));

    /// <summary>Un colore di Windows per nome, nel tema dell'elemento e aggiornato quando cambia.</summary>
    public static T Themed<T>(this T element, Action<T, Func<string, Brush>> apply) where T : FrameworkElement
    {
        void Refresh() => apply(element, name => ThemeBrush(name, element.ActualTheme));
        element.ActualThemeChanged += (_, _) => Refresh();
        element.Loaded += (_, _) => Refresh();
        Refresh();
        return element;
    }

    private static Brush ThemeBrush(string name, ElementTheme theme)
    {
        // I dizionari dei temi si chiamano "Default" (scuro), "Light" e "HighContrast".
        var themeName = new AccessibilitySettings().HighContrast ? "HighContrast" : theme == ElementTheme.Light ? "Light" : "Default";
        return Find(Application.Current.Resources, themeName, name) ?? new SolidColorBrush(theme == ElementTheme.Light ? Colors.Black : Colors.White);
    }

    private static Brush? Find(ResourceDictionary resources, string theme, string name)
    {
        if (resources.ThemeDictionaries.TryGetValue(theme, out var found) && found is ResourceDictionary dictionary && dictionary.TryGetValue(name, out var brush)) return brush as Brush;
        foreach (var merged in resources.MergedDictionaries)
        {
            if (Find(merged, theme, name) is { } inner) return inner;
        }
        return null;
    }

    public static Style? Style(string name) => Application.Current.Resources.TryGetValue(name, out var style) ? style as Style : null;

    public static TextBlock Text(string text, double size = 14, bool strong = false, double opacity = 1, int lines = 0) => new()
    {
        Text = text,
        FontSize = size,
        FontWeight = strong ? FontWeights.SemiBold : FontWeights.Normal,
        FontFamily = size >= 20 ? Display : FontFamily.XamlAutoFontFamily,
        Opacity = opacity,
        TextWrapping = TextWrapping.Wrap,
        TextTrimming = TextTrimming.CharacterEllipsis,
        MaxLines = lines,
    };

    public static FontIcon Icon(string glyph, double size = 16) => new() { Glyph = glyph, FontSize = size };

    /// <summary>Icona e testo, per il contenuto di un pulsante.</summary>
    public static StackPanel Label(string glyph, string text, double size = 15)
    {
        var panel = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
        panel.Children.Add(Icon(glyph, size + 1));
        panel.Children.Add(new TextBlock { Text = text, FontSize = size });
        return panel;
    }

    public static Button IconButton(string glyph, string name, Action action, double size = 40)
    {
        var button = new Button
        {
            Content = Icon(glyph),
            Width = size,
            Height = size,
            Padding = new Thickness(0),
            Background = new SolidColorBrush(Colors.Transparent),
            BorderThickness = new Thickness(0),
        };
        button.Named(name).Click += (_, _) => action();
        return button;
    }

    /// <summary>Nome per l'Assistente vocale e, passando con il mouse, per tutti.</summary>
    public static T Named<T>(this T element, string name) where T : FrameworkElement
    {
        AutomationProperties.SetName(element, name);
        ToolTipService.SetToolTip(element, name);
        return element;
    }

    /// <summary>L'indirizzo di un file. Va già codificato: a WinRT arriva il testo com'è e un "#" nel nome lo troncherebbe.</summary>
    public static Uri Address(string path) => new(new Uri(path).AbsoluteUri);

    /// <summary>Una foto ridotta alla misura che serve: intera occuperebbe centinaia di MB.</summary>
    public static BitmapImage Picture(string path, int height)
    {
        var image = new BitmapImage { DecodePixelHeight = height };
        image.UriSource = Address(path);
        return image;
    }

    /// <summary>Sfumatura verticale o orizzontale fra due colori neri più o meno trasparenti.</summary>
    public static LinearGradientBrush Shade(double from, double to, Point start, Point end)
    {
        static Color Black(double opacity) => Color.FromArgb((byte)(opacity * 255), 4, 7, 14);
        var brush = new LinearGradientBrush { StartPoint = start, EndPoint = end };
        brush.GradientStops.Add(new GradientStop { Color = Black(from), Offset = 0 });
        brush.GradientStops.Add(new GradientStop { Color = Black(to), Offset = 1 });
        return brush;
    }

    /// <summary>Scheda con una foto a tutta superficie e il nome sopra; si ingrandisce appena con il mouse.</summary>
    public static Button PhotoCard(string title, string subtitle, string? cover, bool inUse, Action action, double height = 128)
    {
        var content = new Grid { Height = height };
        content.Children.Add(new Border { Background = Shade(0.55, 0.85, new Point(0, 0), new Point(1, 1)) });
        if (cover != null) content.Children.Add(new Image { Source = Picture(cover, 300), Stretch = Stretch.UniformToFill, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });
        content.Children.Add(new Border { Background = Shade(0, 0.86, new Point(0, 0.25), new Point(0, 1)) });
        var texts = new StackPanel { VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(14, 0, 14, 12) };
        texts.Children.Add(Text(title, 15, strong: true, lines: 1));
        texts.Children.Add(Text(subtitle, 12, opacity: 0.85, lines: 1));
        content.Children.Add(texts);
        if (inUse)
        {
            content.Children.Add(new Border
            {
                Background = (Brush)Application.Current.Resources["AccentFillColorDefaultBrush"],
                CornerRadius = new CornerRadius(10),
                Padding = new Thickness(9, 2, 9, 3),
                Margin = new Thickness(10),
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Child = new TextBlock { Text = App.Text["collection.in_use"], FontSize = 12, Foreground = (Brush)Application.Current.Resources["TextOnAccentFillColorPrimaryBrush"] },
            });
        }
        var card = new Button
        {
            Content = content,
            // Sopra una foto scura i testi sono chiari con qualunque tema.
            RequestedTheme = ElementTheme.Dark,
            Padding = new Thickness(0),
            CornerRadius = new CornerRadius(8),
            HorizontalAlignment = HorizontalAlignment.Stretch,
            HorizontalContentAlignment = HorizontalAlignment.Stretch,
            BorderBrush = Brush(50, 255, 255, 255),
        };
        AutomationProperties.SetName(card, inUse ? $"{title}, {subtitle}, {App.Text["collection.in_use"]}" : $"{title}, {subtitle}");
        card.Click += (_, _) => action();
        if (Animations)
        {
            card.ScaleTransition = new Vector3Transition { Duration = TimeSpan.FromMilliseconds(160) };
            card.SizeChanged += (_, size) => card.CenterPoint = new Vector3((float)size.NewSize.Width / 2, (float)size.NewSize.Height / 2, 0);
            card.PointerEntered += (_, _) => card.Scale = new Vector3(1.03f);
            card.PointerExited += (_, _) => card.Scale = Vector3.One;
        }
        return card;
    }

    /// <summary>Porta l'opacità al valore voluto; subito, se le animazioni sono spente.</summary>
    public static void Fade(UIElement element, double to, int milliseconds, Action? done = null)
    {
        if (!Animations) milliseconds = 0;
        var animation = new DoubleAnimation { To = to, Duration = TimeSpan.FromMilliseconds(milliseconds), EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut } };
        Storyboard.SetTarget(animation, element);
        Storyboard.SetTargetProperty(animation, "Opacity");
        var story = new Storyboard { Children = { animation } };
        if (done != null) story.Completed += (_, _) => done();
        story.Begin();
    }
}

/// <summary>Una schermata che scorre in verticale quando non sta nella finestra.</summary>
internal abstract partial class ScrollPage : UserControl
{
    protected UIElement Body
    {
        set => Content = new ScrollViewer { HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled, Content = value };
    }
}

/// <summary>Il puntatore del mouse, nascosto mentre si guardano le foto.</summary>
internal static partial class Pointer
{
    private static bool visible = true;

    [LibraryImport("user32.dll")]
    private static partial int ShowCursor([MarshalAs(UnmanagedType.Bool)] bool show);

    public static void Show(bool on)
    {
        // Windows conta le richieste: una sola per ogni cambio.
        if (on == visible) return;
        visible = on;
        ShowCursor(on);
    }
}

/// <summary>Durante lo slideshow il PC non si sospende e lo schermo resta acceso.</summary>
internal static partial class Awake
{
    private const uint Continuous = 0x8000_0000, SystemRequired = 1, DisplayRequired = 2;

    [LibraryImport("kernel32.dll")]
    private static partial uint SetThreadExecutionState(uint flags);

    public static void Set(bool on) => SetThreadExecutionState(on ? Continuous | SystemRequired | DisplayRequired : Continuous);
}
