# Prova temporanea: di chi è la riga bianca in cima allo slideshow?
param([string]$App)
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class W {
  public struct R { public int L,T,Rt,B; public override string ToString(){ return L+","+T+" "+Rt+","+B; } }
  public struct P { public int X,Y; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(P p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", EntryPoint="GetWindowLongPtrW")] public static extern IntPtr GetLong(IntPtr h, int i);
  [DllImport("user32.dll", EntryPoint="SetWindowLongPtrW")] public static extern IntPtr SetLong(IntPtr h, int i, IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int e, uint f);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public delegate bool Cb(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, Cb c, IntPtr l);
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  public static string Class(IntPtr h){ var s=new StringBuilder(200); GetClassName(h,s,200); return s.ToString(); }
  public static string Info(IntPtr h){ R w,c; GetWindowRect(h,out w); GetClientRect(h,out c); var p=new P(); ClientToScreen(h,ref p); return Class(h)+" finestra="+w+" interno="+p.X+","+p.Y+" "+c.Rt+"x"+c.B+" stile="+GetLong(h,-16).ToString("X")+" ex="+GetLong(h,-20).ToString("X"); }
  public static string Tree(IntPtr h){ var s=Info(h); EnumChildWindows(h,(c,l)=>{ s+="\n   "+Info(c); return true; },IntPtr.Zero); return s; }
}
'@
[W]::SetProcessDPIAware() | Out-Null
$shot = New-Object System.Drawing.Bitmap 8, 4
function Rows([string]$When) {
    Start-Sleep -Milliseconds 900
    $g = [System.Drawing.Graphics]::FromImage($shot); $g.CopyFromScreen(900, 0, 0, 0, $shot.Size); $g.Dispose()
    Write-Host "$When : $((0..3 | ForEach-Object { $shot.GetPixel(2, $_).Name }) -join ' ')"
}
Rows 'senza app'
$env:FOTOFESTA_SCREENSHOT = 'slideshow'; $env:FOTOFESTA_LANGUAGE = 'it-IT'; $env:FOTOFESTA_DATA = Join-Path $env:TEMP 'riga'
$p = Start-Process -PassThru (Join-Path $App 'FotoFesta.exe'); Start-Sleep 14; $p.Refresh(); $h = $p.MainWindowHandle
Write-Host ([W]::Tree($h))
$at = New-Object W+P; $at.X = 900; $at.Y = 0; Write-Host "sotto 900,0: $([W]::Class([W]::WindowFromPoint($at)))"
Rows 'slideshow'
Add-Type 'using System; using System.Runtime.InteropServices; public static class F { [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t); }'
$child = [F]::FindWindowEx($h, 0, 'Microsoft.UI.Content.DesktopChildSiteBridge', $null)
$r = New-Object W+R; [W]::GetClientRect($h, [ref]$r) | Out-Null
[W]::SetWindowPos($child, 0, 0, 0, $r.Rt, $r.B, 0x14) | Out-Null; Rows 'interfaccia spostata a mano'; Write-Host ([W]::Tree($h))
Start-Sleep 9; Rows 'dopo la foto seguente'
Stop-Process $p -Force
