using System.Globalization;
using FotoFesta.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
using Windows.Media.Core;
using Windows.Media.Playback;
using Windows.Storage;
using Windows.System;

namespace FotoFesta;

/// <summary>Lo slideshow a tutta finestra, con i comandi che compaiono muovendo il mouse.</summary>
internal sealed partial class SlideshowView : Grid
{
    private readonly IReadOnlyList<MediaItem> items;
    private readonly AppSettings settings;
    private readonly MainWindow window;
    private readonly PlaybackOrder order = new();
    private readonly Grid slides = new();
    private readonly Border bar;
    private readonly Button pause;
    private readonly TextBlock clock = Ui.Text("", 26, strong: true);
    private readonly DispatcherTimer next = new();
    private readonly DispatcherTimer hide = new() { Interval = TimeSpan.FromSeconds(3) };
    private readonly DispatcherTimer seconds = new() { Interval = TimeSpan.FromSeconds(1) };
    private MediaPlayer? player;
    private int index;
    private int step = 1;
    private int failures;
    private bool paused;
    private bool closed;
    private Windows.Foundation.Point? pointer;

    public SlideshowView(IReadOnlyList<MediaItem> items, AppSettings settings, MainWindow window)
    {
        this.items = items;
        this.settings = settings;
        this.window = window;
        RequestedTheme = ElementTheme.Dark;
        Background = Ui.Brush(255, 0, 0, 0);
        AutomationProperties.SetName(this, App.Text["settings.slideshow"]);

        pause = Ui.IconButton("\uE769", App.Text["slide.pause"], TogglePause);
        bar = new Border
        {
            Background = new AcrylicBrush { TintColor = Windows.UI.Color.FromArgb(255, 20, 22, 30), TintOpacity = 0.55, FallbackColor = Windows.UI.Color.FromArgb(235, 28, 30, 38) },
            BorderBrush = Ui.Brush(40, 255, 255, 255),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(8),
            Padding = new Thickness(6),
            Margin = new Thickness(0, 0, 0, 36),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Bottom,
            Child = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 4,
                Children =
                {
                    Ui.IconButton("\uE892", App.Text["slide.previous"], () => Move(-1)),
                    pause,
                    Ui.IconButton("\uE893", App.Text["slide.next"], () => Move(1)),
                    Ui.IconButton("\uE740", App.Text["slide.full"], window.ToggleFullScreen),
                    Ui.IconButton("\uE711", App.Text["slide.close"], window.CloseSlideshow),
                },
            },
        };
        clock.HorizontalAlignment = HorizontalAlignment.Right;
        clock.VerticalAlignment = VerticalAlignment.Top;
        clock.Margin = new Thickness(0, 34, 40, 0);
        clock.Visibility = settings.Clock ? Visibility.Visible : Visibility.Collapsed;
        Children.Add(slides);
        Children.Add(clock);
        Children.Add(bar);

        next.Interval = TimeSpan.FromSeconds(settings.IntervalSeconds);
        next.Tick += (_, _) => Move(1);
        hide.Tick += (_, _) => ShowBar(false);
        seconds.Tick += (_, _) => ShowTime();
        // Un controllo con il fuoco: i tasti arrivano qui anche prima di premere un pulsante.
        IsTabStop = true;
        AddHandler(KeyDownEvent, new KeyEventHandler(OnKey), handledEventsToo: false);
        PointerMoved += (_, args) =>
        {
            // Windows avvisa anche se sotto il puntatore fermo cambia la foto: conta solo un vero movimento.
            var point = args.GetCurrentPoint(this).Position;
            var moved = pointer is { } last && Math.Abs(point.X - last.X) + Math.Abs(point.Y - last.Y) > 3;
            if (moved || pointer == null) pointer = point;
            if (moved) ShowBar(true);
        };
        PointerPressed += (_, _) => ShowBar(true);
        DoubleTapped += (_, _) => window.ToggleFullScreen();
        // Due clic veloci su "Successiva" non cambiano lo schermo.
        bar.DoubleTapped += (_, args) => args.Handled = true;
        Loaded += (_, _) => Start();
    }

    private void Start()
    {
        Focus(FocusState.Programmatic);
        Awake.Set(true);
        ShowTime();
        if (settings.Clock) seconds.Start();
        index = settings.Shuffle ? Random.Shared.Next(items.Count) : 0;
        order.Reset(items.Count, settings.Shuffle, index);
        ShowBar(true);
        Show();
    }

    /// <summary>Ferma tutto: la vista non si riusa.</summary>
    public void Stop()
    {
        closed = true;
        next.Stop();
        hide.Stop();
        seconds.Stop();
        ReleasePlayer();
        slides.Children.Clear();
        Awake.Set(false);
        Pointer.Show(true);
    }

    private void ShowTime() => clock.Text = DateTime.Now.ToString("t", CultureInfo.CurrentCulture);

    private void OnKey(object sender, KeyRoutedEventArgs args)
    {
        switch (args.Key)
        {
            case VirtualKey.Right or VirtualKey.PageDown or VirtualKey.GamepadRightShoulder or VirtualKey.GamepadDPadRight: Move(1); break;
            case VirtualKey.Left or VirtualKey.PageUp or VirtualKey.GamepadLeftShoulder or VirtualKey.GamepadDPadLeft: Move(-1); break;
            case VirtualKey.Space or VirtualKey.GamepadA: TogglePause(); break;
            case VirtualKey.Escape or VirtualKey.GamepadB: window.CloseSlideshow(); break;
            default: return;
        }
        args.Handled = true;
    }

    private void TogglePause()
    {
        paused = !paused;
        pause.Content = Ui.Icon(paused ? "\uE768" : "\uE769");
        pause.Named(paused ? App.Text["slide.resume"] : App.Text["slide.pause"]);
        if (player != null)
        {
            if (paused) player.Pause(); else player.Play();
        }
        else if (paused) next.Stop();
        else next.Start();
        ShowBar(true);
    }

    private void ShowBar(bool on)
    {
        hide.Stop();
        // Con un pulsante scelto da tastiera la barra resta: nasconderla lascerebbe il fuoco su niente.
        if (!on && FocusManager.GetFocusedElement(XamlRoot) is Button { FocusState: FocusState.Keyboard }) return;
        bar.IsHitTestVisible = on;
        Ui.Fade(bar, on ? 1 : 0, 200);
        Pointer.Show(on);
        if (on) hide.Start();
    }

    private void Move(int direction)
    {
        step = direction;
        index = direction > 0 ? order.Next(index) : order.Previous(index);
        Show();
    }

    private void Show()
    {
        next.Stop();
        if (closed) return;
        ReleasePlayer();
        var item = items[index];
        if (item.IsVideo) ShowVideo(item); else ShowPhoto(item);
    }

    /// <summary>Una foto o un video che non si apre si salta; se non se ne apre nessuno, lo si dice.</summary>
    private void Failed(int which)
    {
        if (closed || which != index) return;
        if (++failures < items.Count) Move(step);
        else window.CloseSlideshow(App.Text["slide.failed"]);
    }

    private void ShowPhoto(MediaItem item)
    {
        var which = index;
        // Alta quanto lo schermo, con il margine per lo zoom; se la foto riempie lo schermo ne serve di più.
        var height = ActualHeight * (XamlRoot?.RasterizationScale ?? 1) * (settings.Fit == FitMode.Crop ? 1.5 : 1.1);
        var slide = new Grid { Background = Ui.Brush(255, 0, 0, 0) };
        var frame = new Grid();
        var source = Ui.Picture(item.Path, Math.Clamp((int)height, 480, 2880), opened: () =>
        {
            if (closed || which != index || !slides.Children.Contains(slide)) return;
            failures = 0;
            if (settings.Motion && Ui.Animations) Animate(frame, item);
            Appear(slide);
            if (!paused) next.Start();
        }, failed: () =>
        {
            slides.Children.Remove(slide);
            Failed(which);
        });
        var photo = new Image { Source = source, Stretch = settings.Fit == FitMode.Crop ? Stretch.UniformToFill : Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        AutomationProperties.SetName(photo, Path.GetFileNameWithoutExtension(item.Path));
        frame.Children.Add(photo);
        if (settings.Fit == FitMode.Blur)
        {
            // Ingrandita da pochi punti è già sfocata: l'acrilico da solo non basta, perché Windows lo spegne
            // con gli effetti di trasparenza o con il risparmio energetico.
            slide.Children.Add(new Image { Source = Ui.Picture(item.Path, 36), Stretch = Stretch.UniformToFill, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center });
            slide.Children.Add(new Border { Background = new AcrylicBrush { TintColor = Windows.UI.Color.FromArgb(255, 0, 0, 0), TintOpacity = 0.35, TintLuminosityOpacity = 0.3, FallbackColor = Windows.UI.Color.FromArgb(110, 0, 0, 0) } });
        }
        slide.Children.Add(frame);
        Add(slide);
    }

    private void ShowVideo(MediaItem item)
    {
        var which = index;
        var current = player = new MediaPlayer { IsMuted = !settings.VideoSound, AutoPlay = !paused };
        // La tastiera e i comandi multimediali di Windows restano alla musica di chi usa il PC.
        current.CommandManager.IsEnabled = false;
        var view = new MediaPlayerElement { AreTransportControlsEnabled = false, Stretch = settings.Fit == FitMode.Crop ? Stretch.UniformToFill : Stretch.Uniform };
        view.SetMediaPlayer(current);
        var slide = new Grid { Background = Ui.Brush(255, 0, 0, 0), Children = { view } };
        // Il lettore avvisa da un altro thread.
        void OnWindow(Action action) => DispatcherQueue.TryEnqueue(() =>
        {
            if (!closed && player == current && which == index) action();
        });
        current.MediaOpened += (_, _) => OnWindow(() =>
        {
            failures = 0;
            Appear(slide);
        });
        current.MediaEnded += (_, _) => OnWindow(() => Move(1));
        current.MediaFailed += (_, _) => OnWindow(() =>
        {
            slides.Children.Remove(slide);
            Failed(which);
        });
        Add(slide);
        Open();

        async void Open()
        {
            try
            {
                var file = await StorageFile.GetFileFromPathAsync(item.Path);
                if (!closed && player == current) current.Source = MediaSource.CreateFromStorageFile(file);
            }
            catch (Exception)
            {
                slides.Children.Remove(slide);
                if (player == current) Failed(which);
            }
        }
    }

    private void ReleasePlayer()
    {
        var old = player;
        player = null;
        if (old == null) return;
        old.Pause();
        old.Dispose();
    }

    private void Add(Grid slide)
    {
        slide.Opacity = 0;
        // Una foto ancora in caricamento, superata da questa, non serve più.
        for (var i = slides.Children.Count - 1; i > 0; i--)
        {
            if (slides.Children[i].Opacity == 0) slides.Children.RemoveAt(i);
        }
        slides.Children.Add(slide);
    }

    private void Appear(Grid slide) => Ui.Fade(slide, 1, 900, () =>
    {
        // Quelle sotto non si vedono più: si libera la loro memoria.
        while (slides.Children.Count > 1 && slides.Children[0] != slide && slides.Children.Contains(slide)) slides.Children.RemoveAt(0);
        if (AutomationPeer.ListenerExists(AutomationEvents.LiveRegionChanged)) FrameworkElementAutomationPeer.FromElement(slide)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
    });

    private void Animate(Grid frame, MediaItem item)
    {
        var motion = KenBurnsMotion.For(item.Path);
        var transform = new CompositeTransform { CenterX = ActualWidth / 2, CenterY = ActualHeight / 2 };
        frame.RenderTransform = transform;
        var story = new Storyboard();
        void Add(string property, double from, double to)
        {
            // Dura più della foto: mentre arriva la prossima il movimento non si ferma.
            var animation = new DoubleAnimation { From = from, To = to, Duration = TimeSpan.FromSeconds(settings.IntervalSeconds + 2) };
            Storyboard.SetTarget(animation, transform);
            Storyboard.SetTargetProperty(animation, property);
            story.Children.Add(animation);
        }
        Add("ScaleX", motion.StartScale, motion.EndScale);
        Add("ScaleY", motion.StartScale, motion.EndScale);
        Add("TranslateX", ActualWidth * KenBurnsMotion.Offset(motion.DirectionX, motion.StartScale), ActualWidth * KenBurnsMotion.Offset(motion.DirectionX, motion.EndScale));
        Add("TranslateY", ActualHeight * KenBurnsMotion.Offset(motion.DirectionY, motion.StartScale), ActualHeight * KenBurnsMotion.Offset(motion.DirectionY, motion.EndScale));
        story.Begin();
    }
}
