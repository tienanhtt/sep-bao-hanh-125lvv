param(
  [Parameter(Mandatory = $true, ParameterSetName = 'File')]
  [string]$OrdersJsonPath,
  [Parameter(Mandatory = $true, ParameterSetName = 'Memory')]
  [AllowEmptyCollection()]
  [object[]]$Orders,
  [string]$PreviousOrdersJsonPath,
  [string]$CachePath,
  [IntPtr]$GridHwnd = [IntPtr]::Zero,
  [switch]$CacheOnly
)

$ErrorActionPreference = 'Stop'
if (!$CachePath) { $CachePath = Join-Path $PSScriptRoot 'sdt_full_cache.json' }

function Normalize-Phone([string]$Value) {
  $digits = $Value -replace '[^0-9]', ''
  if ($digits -match '^84[35789][0-9]{8}$') { return '0' + $digits.Substring(2) }
  return $digits
}

function Test-FullPhone([string]$Value) {
  return (Normalize-Phone $Value) -match '^0[35789][0-9]{8}$'
}

function Test-MaskedMatch([string]$Mask, [string]$Phone) {
  $maskOnly = $Mask -replace '[^0-9*]', ''
  if ($maskOnly.Length -ne 10 -or !$maskOnly.Contains('*') -or !(Test-FullPhone $Phone)) { return $false }
  $pattern = '^' + [regex]::Escape($maskOnly).Replace('\*', '[0-9]') + '$'
  return (Normalize-Phone $Phone) -match $pattern
}

function Save-PhoneJson([string]$Path, [string]$Json) {
  $path = [IO.Path]::GetFullPath($Path)
  $temp = Join-Path ([IO.Path]::GetDirectoryName($path)) ([IO.Path]::GetRandomFileName())
  $backup = $temp + '.bak'
  try {
    [IO.File]::WriteAllText($temp, $Json, [Text.UTF8Encoding]::new($false))
    if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, $backup) }
    else { [IO.File]::Move($temp, $path) }
  } finally {
    if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    if ([IO.File]::Exists($backup)) { [IO.File]::Delete($backup) }
  }
}

if ($PSCmdlet.ParameterSetName -eq 'File') {
  $decoded = Get-Content -LiteralPath $OrdersJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $Orders = @($decoded | Where-Object { $null -ne $_ })
}
$cache = [ordered]@{}
if (Test-Path -LiteralPath $CachePath) {
  try {
    $cacheDocument = Get-Content -LiteralPath $CachePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($cacheDocument.orders) {
      foreach ($entry in $cacheDocument.orders.PSObject.Properties) { $cache[$entry.Name.ToUpperInvariant()] = $entry.Value }
    }
  } catch { Write-Warning 'Không đọc được bộ nhớ SĐT cũ.' }
}

$previous = @{}
if ($PreviousOrdersJsonPath -and (Test-Path -LiteralPath $PreviousOrdersJsonPath)) {
  try {
    $decoded = Get-Content -LiteralPath $PreviousOrdersJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($order in $decoded) {
      if ($order.so -and (Test-FullPhone $order.sdt)) {
        $previous[([string]$order.so).Trim().ToUpperInvariant()] = @{ phone = $order.sdt; imei = $order.imei }
      }
    }
  } catch { Write-Warning 'Không đọc được bản SO trước để giữ SĐT đầy đủ.' }
}

$pending = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
$ordersBySo = @{}
$alreadyFull = 0
$fromCache = 0
$fromGrid = 0
$now = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
foreach ($order in $Orders) {
  $so = ([string]$order.so).Trim().ToUpperInvariant()
  if (!$so) { continue }
  $serial = ([string]$order.imei).Trim().ToUpperInvariant()
  $current = [string]$order.sdt
  if (Test-FullPhone $current) {
    $cache[$so] = @{ imei = $serial; phone = (Normalize-Phone $current); checkedAt = $now; source = 'sep_full' }
    $alreadyFull++
    continue
  }
  $known = $cache[$so]
  if (!$known -or ([string]$known.imei).Trim() -ine $serial -or !(Test-MaskedMatch $current $known.phone)) {
    $known = $previous[$so]
  }
  if ($known -and ([string]$known.imei).Trim() -ieq $serial -and (Test-MaskedMatch $current $known.phone)) {
    $order.sdt = Normalize-Phone $known.phone
    $cache[$so] = @{ imei = $serial; phone = $order.sdt; checkedAt = $now; source = 'same_so' }
    $fromCache++
    continue
  }
  if ($current.Contains('*') -and !$pending.ContainsKey($so)) {
    $pending.Add($so, $current)
    $ordersBySo[$so] = $order
  }
}

if ($pending.Count -gt 0 -and !$CacheOnly) {
  if (!('SepIntakePhoneGrid' -as [type])) {
    Add-Type -ReferencedAssemblies Accessibility.dll -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using Accessibility;

public static class SepIntakePhoneGrid {
    private static Guid accessibleId = new Guid("618736e0-3c3d-11cf-810c-00aa00389b71");
    private static readonly Regex mobile = new Regex(@"^0[35789][0-9]{8}$");
    private const int OffscreenOrInvisible = 0x18000;

    private delegate bool WindowCallback(IntPtr window, IntPtr arg);
    [DllImport("user32.dll")] private static extern bool EnumChildWindows(IntPtr parent, WindowCallback callback, IntPtr arg);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] private static extern bool IsChild(IntPtr parent, IntPtr child);
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] private static extern void SwitchToThisWindow(IntPtr window, bool altTab);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] private static extern IntPtr WindowFromPhysicalPoint(Point point);
    [DllImport("user32.dll")] private static extern bool GetPhysicalCursorPos(out Point point);
    [DllImport("user32.dll")] private static extern bool SetPhysicalCursorPos(int x, int y);
    [DllImport("user32.dll")] private static extern void mouse_event(uint flags, uint x, uint y, uint data, UIntPtr extra);
    [DllImport("oleacc.dll")] private static extern int AccessibleObjectFromWindow(IntPtr window, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object value);
    [DllImport("oleacc.dll")] private static extern int AccessibleChildren(IAccessible group, int first, int size, [Out] object[] children, out int got);

    [StructLayout(LayoutKind.Sequential)]
    private struct Point { public int X, Y; public Point(int x, int y) { X = x; Y = y; } }

    private struct Box {
        public int X, Y, Width, Height;
        public bool Contains(Point p) {
            return p.X >= X && p.X < X + Width && p.Y >= Y && p.Y < Y + Height;
        }
        public Point Center { get { return new Point(X + Width / 2, Y + Height / 2); } }
    }

    private sealed class Grid {
        public IntPtr Window;
        public IAccessible Data, Scrollbar;
        public int SoColumn, PhoneColumn;
    }

    private static IEnumerable<IAccessible> Children(IAccessible group, int max = int.MaxValue) {
        if (group == null) yield break;
        int size = Math.Min(group.accChildCount, max), count;
        if (size < 1) yield break;
        var items = new object[size];
        if (AccessibleChildren(group, 0, size, items, out count) != 0) yield break;
        for (int i = 0; i < count; i++) yield return items[i] as IAccessible;
    }

    private static string Name(IAccessible node) { return node == null ? "" : (node.get_accName(0) ?? "").Trim(); }
    private static string Value(IAccessible node) { return node == null ? "" : (node.get_accValue(0) ?? "").Trim(); }
    private static Box Bounds(IAccessible node) {
        var box = new Box();
        node.accLocation(out box.X, out box.Y, out box.Width, out box.Height, 0);
        return box;
    }

    private static Grid ReadGrid(IntPtr window) {
        if (window == IntPtr.Zero || !IsWindowVisible(window)) return null;
        object accessible;
        if (AccessibleObjectFromWindow(window, 0xfffffffc, ref accessibleId, out accessible) != 0) return null;
        var root = accessible as IAccessible;
        IAccessible header = null, data = null, vertical = null;
        foreach (var child in Children(root)) {
            string label = Name(child);
            if (label == "Vùng Tiêu đề đầu") header = child;
            if (label == "Vùng Dữ liệu") data = child;
            if (label == "thanh cuộn") {
                var box = Bounds(child);
                if (box.Height > box.Width) vertical = child;
            }
        }
        if (header == null || header.accChildCount < 70 || data == null) return null;
        var headings = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var cell in Children(header)) headings.Add(Name(cell));
        if (!headings.Contains("IMEI") || !headings.Contains("Ngày TN") || !headings.Contains("SĐT")) return null;
        foreach (var row in Children(data)) {
            if (row == null) continue;
            var cells = new List<IAccessible>(Children(row));
            int so = cells.FindIndex(cell => Regex.IsMatch(Name(cell), @"^S[OỐ](?: SO)?\s+(?:row|dòng)\s*\d+$", RegexOptions.IgnoreCase));
            int phone = cells.FindIndex(cell => Regex.IsMatch(Name(cell), @"^SĐT\s+(?:row|dòng)\s*\d+$", RegexOptions.IgnoreCase));
            if (so >= 0 && phone >= 0) return new Grid { Window = window, Data = data, Scrollbar = vertical, SoColumn = so, PhoneColumn = phone };
        }
        return null;
    }

    private static bool TryClick(IntPtr main, IntPtr grid, Point point) {
        if (GetForegroundWindow() != main) return false;
        var atPoint = WindowFromPhysicalPoint(point);
        if ((atPoint != grid && !IsChild(grid, atPoint)) || !SetPhysicalCursorPos(point.X, point.Y)) return false;
        mouse_event(2, 0, 0, 0, UIntPtr.Zero);
        mouse_event(4, 0, 0, 0, UIntPtr.Zero);
        return true;
    }

    private static string MatchingPhone(string mask, string candidate) {
        string phone = Regex.Replace(candidate, @"[^0-9]", "");
        if (Regex.IsMatch(phone, @"^84[35789][0-9]{8}$")) phone = "0" + phone.Substring(2);
        string expected = Regex.Replace(mask, @"[^0-9*]", "");
        if (!mobile.IsMatch(phone) || expected.Length != 10 || !expected.Contains("*")) return null;
        for (int i = 0; i < 10; i++) {
            if (expected[i] != '*' && expected[i] != phone[i]) return null;
        }
        return phone;
    }

    private static void ReadVisible(IntPtr main, Grid grid, Dictionary<string,string> targets,
        Dictionary<string,string> found, HashSet<string> attempted, Stopwatch clock) {
        Box viewport = Bounds(grid.Data);
        int limit = Math.Max(grid.SoColumn, grid.PhoneColumn) + 1;
        foreach (var row in Children(grid.Data)) {
            if (clock.ElapsedMilliseconds > 45000 || GetForegroundWindow() != main) return;
            if (row == null || (Convert.ToInt32(row.get_accState(0)) & OffscreenOrInvisible) != 0) continue;
            var cells = new List<IAccessible>(Children(row, limit));
            if (cells.Count != limit) continue;
            var soCell = cells[grid.SoColumn];
            var phoneCell = cells[grid.PhoneColumn];
            if (soCell == null || phoneCell == null) continue;
            string so = Value(soCell), mask;
            if (!targets.TryGetValue(so, out mask) || found.ContainsKey(so) || attempted.Contains(so)) continue;
            string shown = Value(phoneCell);
            string full = MatchingPhone(mask, shown);
            if (full != null) { found[so] = full; continue; }
            if (!shown.Contains("*") || Regex.Replace(shown, @"[^0-9*]", "") != Regex.Replace(mask, @"[^0-9*]", "")) continue;
            Box bounds = Bounds(phoneCell);
            // The eye is owner-drawn inside the trailing edge of the verified MSAA cell.
            var eye = new Point(bounds.X + bounds.Width - Math.Max(3, bounds.Height / 3), bounds.Center.Y);
            if (bounds.Width < bounds.Height || !viewport.Contains(eye) || !bounds.Contains(eye)) continue;
            if (!Value(soCell).Equals(so, StringComparison.OrdinalIgnoreCase) || Value(phoneCell) != shown) continue;
            if (!TryClick(main, grid.Window, eye)) continue;
            attempted.Add(so);
            for (int i = 0; i < 10 && GetForegroundWindow() == main; i++) {
                Thread.Sleep(75);
                if (!Value(soCell).Equals(so, StringComparison.OrdinalIgnoreCase)) break;
                full = MatchingPhone(mask, Value(phoneCell));
                if (full != null) { found[so] = full; break; }
            }
        }
    }

    private static bool StepScroll(IntPtr main, Grid grid, string label) {
        if (grid.Scrollbar == null || GetForegroundWindow() != main) return false;
        string before = Value(grid.Scrollbar);
        foreach (var control in Children(grid.Scrollbar)) {
            if (Name(control) != label) continue;
            var box = Bounds(control);
            if (box.Width <= 0 || box.Height <= 0) return false;
            try { control.accDoDefaultAction(0); } catch (COMException) {}
            Thread.Sleep(120);
            if (Value(grid.Scrollbar) != before) return true;
            if (!TryClick(main, grid.Window, box.Center)) return false;
            Thread.Sleep(160);
            return Value(grid.Scrollbar) != before;
        }
        return false;
    }

    public static Dictionary<string,string> Read(IntPtr main, IntPtr hint, Dictionary<string,string> targets) {
        var found = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        IntPtr lastDpi = SetThreadDpiAwarenessContext(new IntPtr(-4));
        try {
            Grid grid = hint != IntPtr.Zero && IsChild(main, hint) ? ReadGrid(hint) : null;
            if (grid == null) {
                EnumChildWindows(main, (window, unused) => {
                    try { grid = ReadGrid(window); } catch (COMException) {}
                    return grid == null;
                }, IntPtr.Zero);
            }
            if (grid == null) return found;
            if (GetForegroundWindow() != main && !SetForegroundWindow(main)) SwitchToThisWindow(main, true);
            for (int i = 0; i < 5 && GetForegroundWindow() != main; i++) Thread.Sleep(100);
            if (GetForegroundWindow() != main) return found;
            var attempted = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var clock = Stopwatch.StartNew();
            int start;
            if (grid.Scrollbar == null || !int.TryParse(Value(grid.Scrollbar), out start)) start = -1;
            Point cursor;
            bool restoreCursor = GetPhysicalCursorPos(out cursor);
            try {
                ReadVisible(main, grid, targets, found, attempted, clock);
                foreach (string direction in new[] { "Lật trang Xuống", "Lật trang Lên" }) {
                    while (found.Count < targets.Count && clock.ElapsedMilliseconds < 45000 && StepScroll(main, grid, direction))
                        ReadVisible(main, grid, targets, found, attempted, clock);
                }
            } finally {
                int position;
                for (int i = 0; start >= 0 && grid.Scrollbar != null && i < 80 &&
                    int.TryParse(Value(grid.Scrollbar), out position) && position != start; i++) {
                    string direction = start == 0 ? "Lật trang Lên" : position > start ? "Đường Lên" : "Đường Xuống";
                    if (!StepScroll(main, grid, direction)) break;
                }
                if (restoreCursor && GetForegroundWindow() == main) SetPhysicalCursorPos(cursor.X, cursor.Y);
            }
        } catch (COMException) {
            // Keep verified numbers when SEP refreshes the grid during iteration.
        } finally {
            if (lastDpi != IntPtr.Zero) SetThreadDpiAwarenessContext(lastDpi);
        }
        return found;
    }
}
'@
  }
  $sep = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Where-Object MainWindowHandle -NE 0 | Select-Object -First 1
  if ($sep) {
    foreach ($entry in [SepIntakePhoneGrid]::Read($sep.MainWindowHandle, $GridHwnd, $pending).GetEnumerator()) {
      $order = $ordersBySo[$entry.Key]
      if (!(Test-MaskedMatch $order.sdt $entry.Value)) { continue }
      $order.sdt = $entry.Value
      $cache[$entry.Key] = @{ imei = ([string]$order.imei).Trim(); phone = $entry.Value; checkedAt = $now; source = 'tiep_nhan_eye' }
      $fromGrid++
    }
  }
}

if ($cache.Count -gt 0) {
  Save-PhoneJson $CachePath (([ordered]@{ updatedAt = $now; orders = $cache }) | ConvertTo-Json -Depth 6)
}
if ($PSCmdlet.ParameterSetName -eq 'File') {
  Save-PhoneJson $OrdersJsonPath (ConvertTo-Json -InputObject @($Orders) -Depth 8 -Compress)
}
Write-Output ("SDT_CHECK alreadyFull={0} | cache={1} | fromIntake={2} | pending={3}" -f $alreadyFull, $fromCache, $fromGrid, ($pending.Count - $fromGrid))
