using System.Runtime.InteropServices;
using FotoFesta.Core;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.Windows.Storage.Pickers;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics;
using Windows.Storage;
using Windows.System;

namespace FotoFesta;

/// <summary>
/// La finestra: colonna di icone a sinistra, che si allarga con i nomi, e a destra la schermata scelta.
/// Nella Home la foto sta sotto a tutto, anche alla barra del titolo.
/// </summary>
public sealed partial class MainWindow : Window
{
    private readonly Library library;
    private readonly Grid root = new();
    private readonly Backdrop backdrop = new();
    // Il contenuto vuoto la fa alta quanto i pulsanti della finestra: senza, resta più bassa di loro.
    private readonly TitleBar titleBar = new() { Title = "FotoFesta", IsPaneToggleButtonVisible = true, Content = new Grid() };
    private readonly NavigationView navigation = new()
    {
        PaneDisplayMode = NavigationViewPaneDisplayMode.LeftCompact,
        IsPaneOpen = false,
        IsPaneToggleButtonVisible = false,
        IsBackButtonVisible = NavigationViewBackButtonVisible.Collapsed,
        OpenPaneLength = 260,
    };
    private readonly NavigationViewItem home = Item("\uE80F", App.Text["home"]);
    private readonly NavigationViewItem albums = Item("\uE8B9", App.Text["albums"]);
    private readonly InfoBar message = new() { Severity = InfoBarSeverity.Warning, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(24) };
    private SlideshowView? slideshow;

    public MainWindow(Library library)
    {
        this.library = library;
        Title = "FotoFesta";
        SystemBackdrop = new MicaBackdrop();
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory, "FotoFesta.ico"));
        titleBar.IconSource = new ImageIconSource { ImageSource = Ui.Picture(Path.Combine(AppContext.BaseDirectory, "FotoFesta.png"), 48) };
        titleBar.PaneToggleRequested += (_, _) => navigation.IsPaneOpen = !navigation.IsPaneOpen;

        // La foto della Home si vede attraverso: niente fondo, né sotto le schermate né sotto le icone.
        foreach (var name in new[] { "NavigationViewContentBackground", "NavigationViewContentGridBorderBrush" }) navigation.Resources[name] = new SolidColorBrush(Colors.Transparent);
        navigation.MenuItems.Add(home);
        navigation.MenuItems.Add(albums);
        navigation.SelectionChanged += (_, args) => Show(args.IsSettingsSelected ? "settings" : ReferenceEquals(args.SelectedItem, albums) ? "albums" : "home");

        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition());
        Grid.SetRowSpan(backdrop, 2);
        Grid.SetRow(navigation, 1);
        Grid.SetRow(message, 1);
        root.Children.Add(backdrop);
        root.Children.Add(titleBar);
        root.Children.Add(navigation);
        root.Children.Add(message);
        root.AllowDrop = true;
        root.DragOver += OnDragOver;
        root.Drop += OnDrop;
        var full = new KeyboardAccelerator { Key = VirtualKey.F11 };
        full.Invoked += (_, args) =>
        {
            ToggleFullScreen();
            args.Handled = true;
        };
        root.KeyboardAccelerators.Add(full);
        root.KeyboardAcceleratorPlacementMode = KeyboardAcceleratorPlacementMode.Hidden;
        Content = root;
        Frame(true);

        library.Changed += Refresh;
        library.SaveFailed += () => Say(App.Text["settings.save_failed"]);
        Closed += (_, _) => slideshow?.Stop();
        root.Loaded += async (_, _) => await OpenAsync();
        Place();
        navigation.SelectedItem = home;
    }

    private static NavigationViewItem Item(string glyph, string text) => new NavigationViewItem { Icon = Ui.Icon(glyph), Content = text };

    /// <summary>Bordo e barra del titolo dell'app, da togliere a schermo intero.</summary>
    private void Frame(bool on)
    {
        Native.Border(this, on);
        ExtendsContentIntoTitleBar = on;
        titleBar.Visibility = on ? Visibility.Visible : Visibility.Collapsed;
        if (!on) return;
        AppWindow.TitleBar.PreferredHeightOption = TitleBarHeightOption.Tall;
        SetTitleBar(titleBar);
        // I pulsanti della finestra sono nuovi: riprendono il colore giusto per quello che hanno sotto.
        ApplyTheme(navigation.Content is HomePage);
    }

    /// <summary>Misura di partenza: comoda, ma mai più grande dello schermo.</summary>
    private void Place()
    {
        var area = DisplayArea.GetFromWindowId(AppWindow.Id, DisplayAreaFallback.Primary).WorkArea;
        var scale = Native.Scale(this);
        var size = new SizeInt32(Math.Min((int)(1280 * scale), area.Width), Math.Min((int)(820 * scale), area.Height));
        AppWindow.MoveAndResize(new RectInt32(area.X + (area.Width - size.Width) / 2, area.Y + (area.Height - size.Height) / 2, size.Width, size.Height));
        if (AppWindow.Presenter is OverlappedPresenter presenter)
        {
            presenter.PreferredMinimumWidth = (int)(720 * scale);
            presenter.PreferredMinimumHeight = (int)(560 * scale);
        }
    }

    private async Task OpenAsync()
    {
        await library.ScanAsync();
        switch (App.Option("SCREENSHOT"))
        {
            case "albums": ShowAlbums(); break;
            case "menu": navigation.IsPaneOpen = true; break;
            case "settings": navigation.SelectedItem = navigation.SettingsItem; break;
            case "slideshow": StartSlideshow(); break;
            case "after":
                StartSlideshow();
                await Task.Delay(2500);
                CloseSlideshow();
                break;
        }
    }

    private void Show(string page)
    {
        var onHome = page == "home";
        navigation.Content = page switch
        {
            "albums" => new AlbumsPage(library, this),
            "settings" => new SettingsPage(library),
            _ => new HomePage(library, this),
        };
        backdrop.Run(onHome && slideshow == null);
        ApplyTheme(onHome);
    }

    public void ShowAlbums() => navigation.SelectedItem = albums;

    /// <summary>Nella Home tutto sta sopra una foto scura; altrove vale il tema scelto.</summary>
    private void ApplyTheme(bool onHome)
    {
        root.RequestedTheme = library.Settings.Theme switch { AppTheme.Light => ElementTheme.Light, AppTheme.Dark => ElementTheme.Dark, _ => ElementTheme.Default };
        titleBar.RequestedTheme = navigation.RequestedTheme = onHome ? ElementTheme.Dark : ElementTheme.Default;
        var dark = onHome || slideshow != null || root.ActualTheme == ElementTheme.Dark;
        AppWindow.TitleBar.PreferredTheme = dark ? TitleBarTheme.Dark : TitleBarTheme.Light;
    }

    private void Refresh()
    {
        backdrop.Use(library.Items);
        switch (navigation.Content)
        {
            case HomePage page: page.Refresh(); break;
            case AlbumsPage page: page.Refresh(); break;
        }
        ApplyTheme(navigation.Content is HomePage);
    }

    private void Say(string text)
    {
        message.Message = text;
        message.IsOpen = true;
    }

    // Slideshow

    public void StartSlideshow()
    {
        var items = library.Items;
        if (items.Count == 0 || slideshow != null) return;
        message.IsOpen = false;
        slideshow = new SlideshowView(items, library.Settings, this);
        Grid.SetRowSpan(slideshow, 2);
        root.Children.Add(slideshow);
        backdrop.Run(false);
        FullScreen(true);
        ApplyTheme(navigation.Content is HomePage);
    }

    public void CloseSlideshow() => CloseSlideshow(null);

    public void CloseSlideshow(string? reason)
    {
        if (slideshow == null) return;
        slideshow.Stop();
        root.Children.Remove(slideshow);
        slideshow = null;
        FullScreen(false);
        var onHome = navigation.Content is HomePage;
        backdrop.Run(onHome);
        ApplyTheme(onHome);
        navigation.Focus(FocusState.Programmatic);
        if (reason != null) Say(reason);
    }

    public void ToggleFullScreen() => FullScreen(AppWindow.Presenter.Kind != AppWindowPresenterKind.FullScreen);

    private void FullScreen(bool on)
    {
        if (on == (AppWindow.Presenter.Kind == AppWindowPresenterKind.FullScreen)) return;
        // Con la barra del titolo nell'app WinUI lascia libera la prima riga di punti, per il bordo della finestra.
        // Va tolta prima di allargarsi, o la riga resta: bianca, e su un televisore si vede.
        if (on) Frame(false);
        AppWindow.SetPresenter(on ? AppWindowPresenterKind.FullScreen : AppWindowPresenterKind.Default);
        if (!on) Frame(true);
    }

    // Cartelle

    public async Task PickFolderAsync()
    {
        var picker = new FolderPicker(AppWindow.Id) { SuggestedStartLocation = PickerLocationId.PicturesLibrary };
        if (await picker.PickSingleFolderAsync() is { } folder) await library.AddAsync(folder.Path);
    }

    private static void OnDragOver(object sender, DragEventArgs args)
    {
        if (!args.DataView.Contains(StandardDataFormats.StorageItems)) return;
        args.AcceptedOperation = DataPackageOperation.Link;
        args.DragUIOverride.Caption = App.Text["drop"];
    }

    /// <summary>Cartelle trascinate sulla finestra; di un file si prende la cartella in cui sta.</summary>
    private async void OnDrop(object sender, DragEventArgs args)
    {
        if (!args.DataView.Contains(StandardDataFormats.StorageItems)) return;
        var dropped = await args.DataView.GetStorageItemsAsync();
        var folders = dropped.Select(item => item is IStorageFolder ? item.Path : Path.GetDirectoryName(item.Path));
        foreach (var folder in folders.OfType<string>().Where(path => path.Length > 0).Distinct(MediaLibrary.PathComparer).ToList()) await library.AddAsync(folder);
    }
}

/// <summary>Quello che WinUI non offre ancora sulla finestra.</summary>
internal static partial class Native
{
    [LibraryImport("user32.dll")]
    private static partial uint GetDpiForWindow(nint window);

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmSetWindowAttribute(nint window, uint attribute, in uint value, uint size);

    private static nint Handle(Window window) => WinRT.Interop.WindowNative.GetWindowHandle(window);

    /// <summary>Ingrandimento dello schermo in cui sta la finestra: 1 al 100%.</summary>
    public static double Scale(Window window) => GetDpiForWindow(Handle(window)) / 96.0;

    /// <summary>Il bordo sottile di Windows 11, da togliere a schermo intero. Su Windows 10 non c'è: la richiesta si ignora.</summary>
    public static void Border(Window window, bool on) => DwmSetWindowAttribute(Handle(window), 34, on ? 0xFFFF_FFFF : 0xFFFF_FFFE, sizeof(uint));
}
