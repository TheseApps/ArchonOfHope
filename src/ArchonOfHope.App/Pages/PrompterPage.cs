using ArchonOfHope.Services;
using CommunityToolkit.Maui.Core;
using CommunityToolkit.Maui.Views;

namespace ArchonOfHope.Pages;

/// <summary>
/// Selfie camera with one card of text at a time over it.
/// Cards come from a content file, separated by lines of "---".
/// Tap right half = next, left half = previous. REC starts and stops recording.
/// </summary>
public class PrompterPage : ContentPage
{
    private readonly ContentService _content;
    private readonly string _path;

    private readonly CameraView _camera = new();
    private readonly Label _card = new()
    {
        FontSize = 30,
        FontAttributes = FontAttributes.Bold,
        TextColor = Colors.White,
        HorizontalTextAlignment = TextAlignment.Center,
        VerticalOptions = LayoutOptions.Start,
        Margin = new Thickness(20, 40, 20, 0),
        Shadow = new Shadow { Brush = Brush.Black, Radius = 6, Opacity = 1, Offset = new Point(0, 0) }
    };
    private readonly Label _counter = new() { TextColor = Colors.White, FontSize = 14, Opacity = 0.8 };
    private readonly Button _prev = Pill("◀ Prev");
    private readonly Button _next = Pill("Next ▶");
    private readonly Button _rec = Pill("● REC");

    private List<string> _cards = new() { "…" };
    private int _index;
    private bool _recording;
    private string? _videoFile;
    private FileStream? _videoStream;

    public PrompterPage(ContentService content, string path, string title)
    {
        _content = content;
        _path = path;
        Title = title;
        BackgroundColor = Colors.Black;

        // Tap zones over the camera: left = prev, right = next.
        var left = new BoxView { Color = Colors.Transparent };
        left.GestureRecognizers.Add(new TapGestureRecognizer { Command = new Command(Prev) });
        var right = new BoxView { Color = Colors.Transparent };
        right.GestureRecognizers.Add(new TapGestureRecognizer { Command = new Command(Next) });
        var zones = new Grid { ColumnDefinitions = Columns(2) };
        zones.Add(left, 0);
        zones.Add(right, 1);

        _prev.Clicked += (_, _) => Prev();
        _next.Clicked += (_, _) => Next();
        _rec.Clicked += async (_, _) => await ToggleRecordingAsync();

        var bar = new Grid
        {
            ColumnDefinitions = Columns(3),
            Padding = new Thickness(12, 8, 12, 24),
            ColumnSpacing = 10,
            VerticalOptions = LayoutOptions.End
        };
        bar.Add(_prev, 0);
        bar.Add(_rec, 1);
        bar.Add(_next, 2);

        _counter.HorizontalOptions = LayoutOptions.Center;
        _counter.VerticalOptions = LayoutOptions.End;
        _counter.Margin = new Thickness(0, 0, 0, 90);

        Content = new Grid { Children = { _camera, zones, _card, _counter, bar } };
    }

    protected override async void OnAppearing()
    {
        base.OnAppearing();
        DeviceDisplay.Current.KeepScreenOn = true;
        await LoadCardsAsync();
        await StartCameraAsync();
    }

    protected override async void OnDisappearing()
    {
        base.OnDisappearing();
        DeviceDisplay.Current.KeepScreenOn = false;
        if (_recording) await ToggleRecordingAsync();
        _camera.StopCameraPreview();
    }

    private async Task LoadCardsAsync()
    {
        var text = await _content.GetTextAsync(_path);
        _cards = ParseCards(text);
        if (_cards.Count == 0) _cards.Add("(no cards)");
        _index = Math.Clamp(_index, 0, _cards.Count - 1);
        Show();
    }

    /// <summary>Split on lines that are just "---". Lines starting with "//" are notes to self, not shown.</summary>
    public static List<string> ParseCards(string text)
    {
        var cards = new List<string>();
        var current = new List<string>();
        foreach (var raw in text.Replace("\r", "").Split('\n'))
        {
            var line = raw.TrimEnd();
            if (line.Trim() == "---")
            {
                Flush();
                continue;
            }
            if (line.TrimStart().StartsWith("//")) continue;
            current.Add(line);
        }
        Flush();
        return cards;

        void Flush()
        {
            var card = string.Join("\n", current).Trim();
            if (card.Length > 0) cards.Add(card);
            current.Clear();
        }
    }

    private void Next() { if (_index < _cards.Count - 1) { _index++; Show(); } }
    private void Prev() { if (_index > 0) { _index--; Show(); } }

    private void Show()
    {
        _card.Text = _cards[_index];
        _counter.Text = $"{_index + 1} / {_cards.Count}";
    }

    private async Task StartCameraAsync()
    {
        try
        {
            if (await Permissions.RequestAsync<Permissions.Camera>() != PermissionStatus.Granted)
            {
                _card.Text = "Camera permission is off. Turn it on in Settings.";
                return;
            }
            await Permissions.RequestAsync<Permissions.Microphone>();

            var cams = await _camera.GetAvailableCameras(CancellationToken.None);
            _camera.SelectedCamera = cams.FirstOrDefault(c => c.Position == CameraPosition.Front) ?? cams.FirstOrDefault();
            await _camera.StartCameraPreview(CancellationToken.None);
        }
        catch (Exception ex)
        {
            await DisplayAlert("Camera", ex.Message, "OK");
        }
    }

    private async Task ToggleRecordingAsync()
    {
        try
        {
            if (!_recording)
            {
                _videoFile = Path.Combine(FileSystem.CacheDirectory, $"take-{DateTime.Now:yyyyMMdd-HHmmss}.mp4");
                _videoStream = File.Create(_videoFile);
                await _camera.StartVideoRecording(_videoStream, CancellationToken.None);
                _recording = true;
                _rec.Text = "■ STOP";
                _rec.BackgroundColor = Colors.DarkRed;
            }
            else
            {
                _recording = false;
                await _camera.StopVideoRecording(CancellationToken.None);
                await _videoStream!.FlushAsync();
                _videoStream.Dispose();
                _videoStream = null;
                _rec.Text = "● REC";
                _rec.BackgroundColor = Color.FromArgb("#CC222222");

                // Hand the take to the OS share sheet: Save to Photos / Files / Drive.
                await Share.Default.RequestAsync(new ShareFileRequest
                {
                    Title = "Save take",
                    File = new ShareFile(_videoFile!, "video/mp4")
                });
            }
        }
        catch (Exception ex)
        {
            _recording = false;
            _videoStream?.Dispose();
            _videoStream = null;
            _rec.Text = "● REC";
            await DisplayAlert("Recording", ex.Message, "OK");
        }
    }

    private static Button Pill(string text) => new()
    {
        Text = text,
        FontSize = 18,
        HeightRequest = 56,
        CornerRadius = 28,
        TextColor = Colors.White,
        BackgroundColor = Color.FromArgb("#CC222222")
    };

    private static ColumnDefinitionCollection Columns(int n) =>
        new(Enumerable.Range(0, n).Select(_ => new ColumnDefinition(GridLength.Star)).ToArray());
}
