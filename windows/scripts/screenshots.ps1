# Schermate dell'app per Windows, per la CI: apre l'eseguibile in ogni situazione e fotografa la finestra.
# Uso: scripts/screenshots.ps1 -App <cartella con FotoFesta.exe> -Out <cartella>
param([string]$App, [string]$Out)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null

Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] public struct Mode {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
        public short SpecVersion, DriverVersion, Size, DriverExtra; public int Fields, X, Y, Orientation, Fixed;
        public short Color, Duplex, YResolution, TTOption, Collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
        public short LogPixels; public int Bits, Width, Height, Flags, Frequency, A, B, C, D, E, F, G, H;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool EnumDisplaySettings(string device, int index, ref Mode mode);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int ChangeDisplaySettings(ref Mode mode, int flags);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
    [StructLayout(LayoutKind.Sequential)] public struct Cursor { public int Size, Flags; public IntPtr Handle; public int X, Y; }
    [DllImport("user32.dll")] public static extern bool GetCursorInfo(ref Cursor cursor);
    public static bool CursorVisible() { var c = new Cursor(); c.Size = Marshal.SizeOf(typeof(Cursor)); GetCursorInfo(ref c); return (c.Flags & 1) != 0; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out Rect rect, int size);
    public static string Resize(int width, int height) {
        var mode = new Mode(); mode.Size = (short)Marshal.SizeOf(typeof(Mode));
        EnumDisplaySettings(null, -1, ref mode);
        mode.Width = width; mode.Height = height; mode.Fields = 0x80000 | 0x100000;
        return ChangeDisplaySettings(ref mode, 0) + " (" + width + "x" + height + ")";
    }
}
'@
[Win]::SetProcessDPIAware() | Out-Null
Write-Host "Schermo: $([Win]::Resize(1920, 1080))"

# Una raccolta di prova: le foto dimostrative in cartelle con nomi veri, una salvata di traverso.
$photos = Join-Path $env:TEMP 'Immagini'
Remove-Item -Recurse -Force $photos -ErrorAction SilentlyContinue
$age = 0
$albums = [ordered]@{
    'Settimana in montagna' = 'mountains', 'picnic', 'coast'; 'Compleanno di Giulia' = 'birthday', 'picnic'
    'Estate in Liguria' = 'coast', 'mountains'; 'Pranzo in campagna' = 'picnic'; 'Ritratti' = @(); 'Natale' = 'birthday'; 'Gita al lago' = 'mountains'
    'Festa #1 100%25 di Niccolò' = 'birthday'; 'Video' = @()
}
foreach ($album in $albums.GetEnumerator()) {
    $folder = New-Item -ItemType Directory -Force (Join-Path $photos $album.Key)
    foreach ($name in $album.Value) { Copy-Item "$App/Demo/demo_$name.jpg" $folder }
    if ($album.Key -eq 'Ritratti') { Copy-Item "$PSScriptRoot/samples/verticale.jpg" $folder }
    if ($album.Key -eq 'Video') { Copy-Item "$PSScriptRoot/samples/video.mp4" $folder }
    Get-ChildItem $folder | ForEach-Object { $_.LastWriteTime = (Get-Date).AddDays(-$age) }
    $age++
}

$failed = $false
function Shot([string]$Name, [string]$Screen, [string]$Theme = 'Light', [string]$Album, [int]$Seconds = 7, [string[]]$Folders = @($photos), [string]$Language = 'it-IT') {
    $data = Join-Path $env:TEMP "fotofesta-$Name"
    New-Item -ItemType Directory -Force $data | Out-Null
    $settings = @{ Folders = $Folders; Theme = $Theme; Clock = $true }
    if ($Album) { $settings.Album = Join-Path $photos $Album }
    $settings | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $data 'settings.json')
    $env:FOTOFESTA_DATA = $data; $env:FOTOFESTA_SCREENSHOT = $Screen; $env:FOTOFESTA_LANGUAGE = $Language
    # Il puntatore in un angolo, o la scheda sotto si solleva.
    [Win]::SetCursorPos(5, 5) | Out-Null
    $log = Join-Path $data 'uscita.txt'
    $process = Start-Process -PassThru (Join-Path $App 'FotoFesta.exe') -RedirectStandardError $log
    Start-Sleep $Seconds
    $process.Refresh()
    if ($process.HasExited -or (Test-Path (Join-Path $data 'errore.txt'))) {
        Write-Host "::error::L'app si e' chiusa o ha dato un errore in $Name (codice $($process.ExitCode))"
        Get-Content (Join-Path $data 'errore.txt'), $log -ErrorAction SilentlyContinue | Select-Object -First 90
        $script:failed = $true
    }
    if (-not $process.HasExited) {
        if ($process.MainWindowHandle -eq 0) { Write-Host "::error::Nessuna finestra in $Name"; $script:failed = $true }
        else {
            [Win]::SetForegroundWindow($process.MainWindowHandle) | Out-Null
            Start-Sleep -Milliseconds 400
            $rect = New-Object Win+Rect
            [Win]::DwmGetWindowAttribute($process.MainWindowHandle, 9, [ref]$rect, 16) | Out-Null
            $image = New-Object System.Drawing.Bitmap ($rect.Right - $rect.Left), ($rect.Bottom - $rect.Top)
            $graphics = [System.Drawing.Graphics]::FromImage($image)
            $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $image.Size)
            $image.Save((Join-Path $Out "$Name.png")); $graphics.Dispose(); $image.Dispose()
            Write-Host "$Name puntatore=$([Win]::CursorVisible()) $($rect.Right - $rect.Left)x$($rect.Bottom - $rect.Top)"
        }
        Stop-Process $process -Force
    }
    $process.WaitForExit()
    # Se non parte nemmeno la prima volta, le altre direbbero la stessa cosa.
    if ($script:failed -and $Name -eq 'home') { exit 1 }
}

# Il primo avvio dopo la compilazione è più lento.
Shot 'home' 'home' -Album 'Settimana in montagna' -Seconds 14
Shot 'home-tutte' 'home' -Theme 'Dark'
Shot 'menu' 'menu' -Album 'Estate in Liguria'
Shot 'demo' 'home' -Folders @((Join-Path $photos 'non esiste'))
Shot 'album-chiaro' 'albums' -Album 'Estate in Liguria'
Shot 'album-scuro' 'albums' -Theme 'Dark'
Shot 'impostazioni-chiaro' 'settings'
Shot 'impostazioni-scuro' 'settings' -Theme 'Dark'
Shot 'slideshow' 'slideshow' -Album 'Settimana in montagna' -Seconds 9
Shot 'slideshow-verticale' 'slideshow' -Album 'Ritratti'
Shot 'slideshow-comandi' 'slideshow' -Album 'Compleanno di Giulia' -Seconds 3
# Nomi con caratteri che negli indirizzi hanno un altro significato.
Shot 'slideshow-nome' 'slideshow' -Album 'Festa #1 100%25 di Niccolò'
Shot 'slideshow-video' 'slideshow' -Album 'Video'
Shot 'home-tedesco' 'home' -Album 'Gita al lago' -Language 'de-DE'
if ($failed) { exit 1 }
