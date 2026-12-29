param(
  [Parameter(Mandatory)][string]$BillCode,
  [string]$BuyerPhone,
  [string]$Serial,
  [Parameter(Mandatory)][string]$ProductName,
  [switch]$InspectOnly
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName System.Windows.Forms, UIAutomationClient, UIAutomationTypes
$source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'sep_intake_helper.ps1') -Raw -Encoding UTF8
$engine = [regex]::Match($source, '(?s)\$code\s*=\s*@"\r?\n(.*?)\r?\n"@')
if (!$engine.Success) { throw 'Không tải được bộ điều khiển SEP.' }
$printSource = @'
public static class SepPrintDesktop {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint command);
    [DllImport("user32.dll")] static extern IntPtr GetParent(IntPtr window);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr window);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Point point);
    [DllImport("user32.dll")] public static extern bool IsChild(IntPtr parent, IntPtr child);
    [DllImport("oleacc.dll")] static extern int AccessibleObjectFromPoint(Point point, out IAccessible element, [MarshalAs(UnmanagedType.Struct)] out object child);
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }

    public static bool HasReportToolbar(IntPtr window) {
        return ReportToolbar(window) != IntPtr.Zero;
    }

    static IntPtr ReportToolbar(IntPtr window) {
        IntPtr toolbar = IntPtr.Zero;
        SepIntakeEngine.EnumChildWindows(window, (h, l) => {
            if (!SepIntakeEngine.IsWindowVisible(h) || SepIntakeEngine.GetAccValue(h) != "Toolbar") return true;
            toolbar = h;
            return false;
        }, IntPtr.Zero);
        return toolbar;
    }

    public static string[] ReportCommands(IntPtr window, bool clickPrint) {
        IntPtr toolbar = ReportToolbar(window);
        return AccessibleCommands(toolbar, window, clickPrint ? @"^(?:Print|In)(?:\.\.\.|…)$" : null);
    }

    public static string[] AccessibleCommands(IntPtr control, IntPtr window, string clickPattern) {
        var names = new List<string>();
        if (control == IntPtr.Zero) return names.ToArray();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object client;
        if (SepIntakeEngine.AccessibleObjectFromWindow(control, 0xFFFFFFFC, ref iid, out client) == 0)
            ReadCommands(client as IAccessible, window, names, clickPattern, 0);
        return names.ToArray();
    }

    static bool ReadCommands(IAccessible parent, IntPtr window, List<string> names, string clickPattern, int depth) {
        if (parent == null || depth > 4) return false;
        int count;
        try { count = parent.accChildCount; } catch { return false; }
        var entries = new object[count];
        int got;
        if (entries.Length == 0 || SepIntakeEngine.AccessibleChildren(parent, 0, entries.Length, entries, out got) != 0) return false;
        for (int i=0; i<got; i++) {
            var child = entries[i] as IAccessible;
            var a = child ?? parent;
            object id = child == null ? entries[i] : 0;
            if (id == null) continue;
            string name = "";
            try { name = (a.get_accName(id) ?? "").Replace("&", "").Trim(); } catch {}
            if (name != "") {
                names.Add(name);
                if (clickPattern != null && System.Text.RegularExpressions.Regex.IsMatch(name, clickPattern, System.Text.RegularExpressions.RegexOptions.IgnoreCase)) {
                    int x,y,w,h;
                    a.accLocation(out x,out y,out w,out h,id);
                    var p = new Point { X = x + w/2, Y = y + h/2 };
                    var hit = WindowFromPoint(p);
                    if (w > 0 && h > 0 && (hit == window || IsChild(window,hit))) {
                        SepIntakeEngine.ClickAt(p.X,p.Y);
                        names.Add("Clicked");
                        return true;
                    }
                }
            }
            if (child != null && ReadCommands(child,window,names,clickPattern,depth+1)) return true;
        }
        return false;
    }

    public static IntPtr[] VisibleWindows(uint pid) {
        var windows = new List<IntPtr>();
        SepIntakeEngine.EnumWindows((h,l) => {
            uint owner;
            SepIntakeEngine.GetWindowThreadProcessId(h,out owner);
            if (owner == pid && SepIntakeEngine.IsWindowVisible(h)) windows.Add(h);
            return true;
        },IntPtr.Zero);
        return windows.ToArray();
    }

    public static bool ClickVatTab(IntPtr window) {
        bool clicked = false;
        SepIntakeEngine.EnumChildWindows(window, (h,l) => {
            if (!SepIntakeEngine.IsWindowVisible(h) || SepIntakeEngine.GetAccValue(h) != "tabBill") return true;
            var bounds = new SepIntakeEngine.RECT();
            if (!SepIntakeEngine.GetWindowRect(h,out bounds)) return true;
            var parentBounds = new SepIntakeEngine.RECT();
            var parent = GetParent(h);
            if (!SepIntakeEngine.GetWindowRect(parent,out parentBounds)) return true;
            for (int y=Math.Max(parentBounds.T,bounds.T-90)+5; y<Math.Min(bounds.T+35,bounds.B); y+=9) {
                for (int x=bounds.L+5; x<Math.Min(bounds.L+500,bounds.R); x+=12) {
                    var point = new Point { X=x, Y=y };
                    var hit = WindowFromPoint(point);
                    if (hit!=parent && !IsChild(parent,hit)) continue;
                    IAccessible a; object id;
                    if (AccessibleObjectFromPoint(point,out a,out id) != 0 || a == null) continue;
                    string name="";
                    try { name=(a.get_accName(id) ?? "").Trim(); } catch {}
                    if (!System.Text.RegularExpressions.Regex.IsMatch(name, @"^H[oóòọỏõ][aáàảãạ]\s+đơn\s+VAT$", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) continue;
                    SepIntakeEngine.ClickAt(x,y);
                    clicked=true;
                    return false;
                }
            }
            // This SEP WinForms build paints both headers in the native tabBill parent's top band.
            // Measure that band's height and header text at the window DPI; the caller verifies the VAT grid.
            int headerHeight = bounds.T - parentBounds.T;
            if (headerHeight < 18 || headerHeight > 100) return true;
            using (var font = new System.Drawing.Font(System.Drawing.SystemFonts.MessageBoxFont.FontFamily,
                       System.Drawing.SystemFonts.MessageBoxFont.SizeInPoints * GetDpiForWindow(h) / 72f,
                       System.Drawing.FontStyle.Bold, System.Drawing.GraphicsUnit.Pixel)) {
                int first = System.Windows.Forms.TextRenderer.MeasureText("Hóa đơn bán lẻ",font).Width;
                int second = System.Windows.Forms.TextRenderer.MeasureText("Hóa đơn VAT",font).Width;
                int center = parentBounds.L + first + headerHeight/2 + second/2;
                foreach (int y in new int[] { parentBounds.T+headerHeight/2, parentBounds.T+headerHeight*3/4, parentBounds.T+headerHeight/3 }) {
                    foreach (int x in new int[] { center, center+headerHeight/2, center-headerHeight/2 }) {
                        var header = new Point { X=x, Y=y };
                        var hit = WindowFromPoint(header);
                        if (hit!=parent && !IsChild(parent,hit)) continue;
                        SepIntakeEngine.ClickAt(x,y);
                        System.Threading.Thread.Sleep(220);
                        if (SepIntakeEngine.FindGridWithHeader(window,"Tên sản phẩm") == IntPtr.Zero) continue;
                        clicked=true;
                        return false;
                    }
                }
            }
            return true;
        },IntPtr.Zero);
        return clicked;
    }

    public static bool OpenBillCell(IntPtr main, IntPtr grid, int index, int column, string code) {
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object client;
        if (SepIntakeEngine.AccessibleObjectFromWindow(grid, 0xFFFFFFFC, ref iid, out client) != 0) return false;
        var table = client as IAccessible;
        if (table == null) return false;
        var children = new object[table.accChildCount];
        int count;
        if (SepIntakeEngine.AccessibleChildren(table, 0, children.Length, children, out count) != 0) return false;
        foreach (object entry in children) {
            var rows = entry as IAccessible;
            if (rows == null || rows.get_accName(0) != "Vùng Dữ liệu" || index >= rows.accChildCount) continue;
            var rowOut = new object[1];
            if (SepIntakeEngine.AccessibleChildren(rows, index, 1, rowOut, out count) != 0 || count != 1) return false;
            var row = rowOut[0] as IAccessible;
            var cellOut = new object[1];
            if (row == null || column >= row.accChildCount || SepIntakeEngine.AccessibleChildren(row, column, 1, cellOut, out count) != 0 || count != 1) return false;
            var cell = cellOut[0] as IAccessible;
            if (cell == null || !String.Equals((cell.get_accValue(0) ?? "").Trim(), code, StringComparison.OrdinalIgnoreCase)) return false;
            int x, y, w, h;
            cell.accLocation(out x, out y, out w, out h, 0);
            if (w <= 0 || h <= 0) return false;
            var p = new Point { X = x + w/2, Y = y + h/2 };
            var target = WindowFromPoint(p);
            if (target != grid && !IsChild(grid, target)) return false;
            SepIntakeEngine.DoubleClickAt(p.X, p.Y);
            return true;
        }
        return false;
    }
}
'@
Add-Type -TypeDefinition ("using Accessibility;`n" + $engine.Groups[1].Value + "`n" + $printSource) -ReferencedAssemblies Accessibility.dll,System.Windows.Forms.dll,System.Drawing.dll
[void][SepPrintDesktop]::SetProcessDPIAware()

function Wait-For([string]$Label, [scriptblock]$Check, [int]$Seconds = 10) {
  $timer = [Diagnostics.Stopwatch]::StartNew()
  do {
    $value = & $Check
    if ($value) { return $value }
    Start-Sleep -Milliseconds 100
  } while ($timer.Elapsed.TotalSeconds -lt $Seconds)
  throw "Không thấy $Label."
}

$script:UiTypeMap = @{
  Button      = [Windows.Automation.ControlType]::Button
  Pane        = [Windows.Automation.ControlType]::Pane
  Edit        = [Windows.Automation.ControlType]::Edit
  ComboBox    = [Windows.Automation.ControlType]::ComboBox
  ListItem    = [Windows.Automation.ControlType]::ListItem
  DataItem    = [Windows.Automation.ControlType]::DataItem
  MenuItem    = [Windows.Automation.ControlType]::MenuItem
  RadioButton = [Windows.Automation.ControlType]::RadioButton
  TabItem     = [Windows.Automation.ControlType]::TabItem
  Text        = [Windows.Automation.ControlType]::Text
  Group       = [Windows.Automation.ControlType]::Group
  Spinner     = [Windows.Automation.ControlType]::Spinner
}

function Get-Ui([IntPtr]$Window, [string]$Name = '.*', [string]$Type = '.*', [switch]$IncludeOffscreen) {
  $root = [Windows.Automation.AutomationElement]::FromHandle($Window)
  $cond = [Windows.Automation.Condition]::TrueCondition
  if ($Type -ne '.*') {
    $parts = @($Type -split '\|' | Where-Object { $script:UiTypeMap.ContainsKey($_) })
    if ($parts.Count -eq 1) {
      $cond = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, $script:UiTypeMap[$parts[0]])
    } elseif ($parts.Count -gt 1) {
      $conds = @($parts | ForEach-Object { [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, $script:UiTypeMap[$_]) })
      $cond = [Windows.Automation.OrCondition]::new($conds)
    }
  }
  $nodes = $root.FindAll([Windows.Automation.TreeScope]::Descendants, $cond)
  foreach ($e in $nodes) {
    try {
      $p = $e.Current
      if (($IncludeOffscreen -or !$p.IsOffscreen) -and $p.ControlType.ProgrammaticName -match "^ControlType\.(?:$Type)$" -and $p.Name.Trim() -match $Name) { $e }
    } catch [Windows.Automation.ElementNotAvailableException] {}
  }
}

function Get-UiValue($Element) {
  $pattern = $null
  if ($Element.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) { return $pattern.Current.Value }
  if ($Element.TryGetCurrentPattern([Windows.Automation.SelectionPattern]::Pattern, [ref]$pattern)) {
    $selection = ($pattern.Current.GetSelection() | ForEach-Object { $_.Current.Name }) -join ' '
    if ($selection) { return $selection }
  }
  if ($Element.Current.NativeWindowHandle -gt 0) {
    $native = [SepIntakeEngine]::GetOnlyAccValue([IntPtr]$Element.Current.NativeWindowHandle)
    if ($native) { return $native }
  }
  return $Element.Current.Name
}

function Invoke-ButtonOrClose([IntPtr]$Dialog, [string]$ButtonPattern = '^&?(?:OK|Đồng ý|Đóng|Close|Có|Yes)$') {
  try { [SepIntakeEngine]::ForceFg($Dialog) } catch {}
  Start-Sleep -Milliseconds 80
  $btn = Get-Control $Dialog $ButtonPattern 'Button|Pane'
  if ($btn) {
    $invoked = $false
    try {
      $inv = $null
      if ($btn.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$inv)) {
        $inv.Invoke()
        $invoked = $true
      }
    } catch {}
    if (!$invoked) {
      try {
        $pt = $btn.GetClickablePoint()
        [SepIntakeEngine]::ClickAt([int]$pt.X, [int]$pt.Y)
      } catch {}
    }
    Start-Sleep -Milliseconds 120
    if ($Dialog -notin @([SepIntakeEngine]::GetTopWindows($sep.Id))) { return $true }
  }
  [void][SepPrintDesktop]::PostMessage($Dialog, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 120
  return ($Dialog -notin @([SepIntakeEngine]::GetTopWindows($sep.Id)))
}

function Dismiss-BlockingSepDialogs([IntPtr]$TargetWindow) {
  if (!$sep) { return $false }
  $dismissed = $false
  $protected = @($TargetWindow, $main, $retail, $report, $dialog) | Where-Object { $_ -and $_ -ne [IntPtr]::Zero }
  for ($pass = 0; $pass -lt 3; $pass++) {
    $foundAny = $false
    foreach ($w in @([SepIntakeEngine]::GetTopWindows($sep.Id))) {
      if ($w -in $protected) { continue }
      $title = ([SepIntakeEngine]::GetText($w) | Out-String).Trim()
      # Never touch main SEP window, retail invoice, report preview, or Print settings dialog
      if ($title -match '^SEP\s*-|^H[oóòọỏõ][aáàảãạ] đơn bán lẻ$|^(?:In|Print)$') { continue }
      if ([SepPrintDesktop]::HasReportToolbar($w)) { continue }
      $foundAny = $true
      $pat = if ($title -match '^(?:Đang in|Printing)$') { '^&?(?:Có|Yes)$' } else { '^&?(?:OK|Đồng ý|Đóng|Close|Hủy|Cancel)$' }
      if (Invoke-ButtonOrClose $w $pat) { $dismissed = $true }
    }
    if (!$foundAny) { break }
  }
  if ($dismissed -and $TargetWindow -ne [IntPtr]::Zero) {
    try { [SepIntakeEngine]::ForceFg($TargetWindow) } catch {}
    Start-Sleep -Milliseconds 120
  }
  return $dismissed
}

function Click-Ui([IntPtr]$Window, $Element) {
  if (!$Element -or !$Element.Current.IsEnabled -or $Element.Current.IsOffscreen) { throw 'Nút cần dùng chưa sẵn sàng.' }
  for ($try = 0; $try -lt 2; $try++) {
    $point = $Element.GetClickablePoint()
    $native = New-Object 'SepPrintDesktop+Point'
    $native.X = [int]$point.X; $native.Y = [int]$point.Y
    $hit = [SepPrintDesktop]::WindowFromPoint($native)
    if ($hit -eq $Window -or [SepPrintDesktop]::IsChild($Window, $hit)) {
      [SepIntakeEngine]::ClickAt($native.X, $native.Y)
      return
    }
    if ($try -eq 0) {
      [void](Dismiss-BlockingSepDialogs $Window)
      try { [SepIntakeEngine]::ForceFg($Window) } catch {}
      Start-Sleep -Milliseconds 120
      continue
    }
    throw 'Cửa sổ in không còn ở trước màn hình.'
  }
}

function Get-Control([IntPtr]$Window, [string]$Label, [string]$Type) {
  $candidates = @(Get-Ui $Window $Label $Type | Where-Object { $_.Current.IsEnabled })
  if ($candidates.Count -eq 1) { return $candidates[0] }
  if ($candidates.Count -gt 1) { throw 'Có nhiều điều khiển cùng tên trong cửa sổ in.' }
  foreach ($group in @(Get-Ui $Window $Label 'Group')) {
    $fields = @($group.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition) | Where-Object {
      $_.Current.IsEnabled -and !$_.Current.IsOffscreen -and $_.Current.ControlType.ProgrammaticName -match "^ControlType\.(?:$Type)$"
    })
    if ($fields.Count -eq 1) { return $fields[0] }
  }
  $labels = @(Get-Ui $Window $Label 'Text')
  if ($labels.Count -ne 1) { return }
  $l = $labels[0].Current.BoundingRectangle
  $near = @(Get-Ui $Window '.*' $Type | Where-Object {
    $r = $_.Current.BoundingRectangle
    $_.Current.IsEnabled -and (($r.Left -ge $l.Right - 2 -and [Math]::Abs(($r.Top+$r.Bottom)-($l.Top+$l.Bottom)) -le 26) -or
      ($r.Top -ge $l.Bottom-2 -and $r.Top -lt $l.Bottom+75 -and [Math]::Abs($r.Left-$l.Left) -lt 55))
  } | Sort-Object { $r = $_.Current.BoundingRectangle; [Math]::Abs($r.Left-$l.Left) + [Math]::Abs($r.Top-$l.Bottom) })
  if ($near.Count) { return $near[0] }
}

function Set-Choice([IntPtr]$Window, $Combo, [string]$Value, [string]$Name, [switch]$VerifyItem) {
  if ((Get-UiValue $Combo) -match $Value) { return }
  $expand = $null
  if ($Combo.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$expand)) { $expand.Expand() }
  else { Click-Ui $Window $Combo }
  $item = Wait-For $Name {
    $items = @(Get-Ui $Window $Value 'ListItem|DataItem|MenuItem|RadioButton')
    if (!$items.Count) {
      $root = [Windows.Automation.AutomationElement]::RootElement
      $condition = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ProcessIdProperty, $Combo.Current.ProcessId)
      foreach ($popup in $root.FindAll([Windows.Automation.TreeScope]::Children, $condition)) {
        $hwnd = [IntPtr]$popup.Current.NativeWindowHandle
        if ($hwnd -ne [IntPtr]::Zero -and $hwnd -ne $Window) { $items += @(Get-Ui $hwnd $Value 'ListItem|DataItem|MenuItem|RadioButton') }
      }
    }
    if ($items.Count -eq 1) { $items[0] }
  } 5
  $select = $null
  if (!$item.TryGetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern, [ref]$select)) { throw "Không chọn được $Name." }
  $select.Select()
  if ($VerifyItem) {
    if ((Get-UiValue $Combo) -match $Value) {
      if ($expand -and $expand.Current.ExpandCollapseState -eq [Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Collapse() }
      return
    }
    if ($expand -and $expand.Current.ExpandCollapseState -ne [Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Expand() }
    $selected = $null
    try {
      $selectedItem = Wait-For $Name { Get-Ui $Window $Value 'ListItem|DataItem|MenuItem|RadioButton' | Select-Object -First 1 } 5
      if (!$selectedItem.TryGetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern,[ref]$selected) -or !$selected.Current.IsSelected) {
        throw "Không xác nhận được lựa chọn $Name."
      }
    } finally {
      if ($expand -and $expand.Current.ExpandCollapseState -eq [Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Collapse() }
    }
    return
  }
  if ($expand -and $expand.Current.ExpandCollapseState -eq [Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Collapse() }
}

function Get-RetailPrintField([IntPtr]$Dialog, [string]$Label, [switch]$Edit) {
  $labelNode = @(Get-Ui $Dialog $Label 'Pane')
  if ($labelNode.Count -ne 1) { return }
  $bounds = $labelNode[0].Current.BoundingRectangle
  $fields = @(Get-Ui $Dialog '.*' 'Pane|Edit' | Where-Object {
    $c = $_.Current
    $r = $c.BoundingRectangle
    $class = [SepIntakeEngine]::GetCls([IntPtr]$c.NativeWindowHandle)
    $isField = if ($Edit) { $class -match '\.EDIT\.' } else { $class -match '\.Window\.b\.' -and !$c.Name }
    $isField -and $c.IsEnabled -and $r.Left -ge $bounds.Right -and [Math]::Abs(($r.Top+$r.Bottom)-($bounds.Top+$bounds.Bottom)) -le 16
  } | Sort-Object { $_.Current.BoundingRectangle.Left })
  if ($fields.Count) { return $fields[0] }
}

function Set-RetailChoice([IntPtr]$Dialog, $Combo, [string]$Pattern) {
  if ((Get-UiValue $Combo) -match $Pattern) { return }
  $c = $Combo.Current
  $before = [SepPrintDesktop]::VisibleWindows([uint32]$c.ProcessId)
  $r = $c.BoundingRectangle
  $p = New-Object 'SepPrintDesktop+Point'
  $p.X = [int]($r.Right - ($r.Height / 3))
  $p.Y = [int](($r.Top + $r.Bottom) / 2)
  $hit = [SepPrintDesktop]::WindowFromPoint($p)
  if ($hit -ne [IntPtr]$c.NativeWindowHandle -and ![SepPrintDesktop]::IsChild([IntPtr]$c.NativeWindowHandle,$hit)) { throw 'Ô chọn thiết lập in đang bị che.' }
  [SepIntakeEngine]::ClickAt($p.X,$p.Y)
  [void](Wait-For 'tùy chọn máy in hoặc lật cạnh dài trong danh sách' {
    foreach ($popup in [SepPrintDesktop]::VisibleWindows([uint32]$c.ProcessId)) {
      if ($popup -notin $before -and 'Clicked' -in [SepPrintDesktop]::AccessibleCommands($popup,$popup,$Pattern)) { return $true }
    }
  } 5)
}

function Set-PrintOptions([IntPtr]$Window, [switch]$Edge) {
  $printerLabel = '^(?:Printer(?: name)?|Destination|Máy in|Tên máy in)\s*:?$'
  $copiesLabel = '^(?:Number of copies|Copies|Số bản(?: in)?)\s*:?$'
  $duplexLabel = '^(?:In trên cả hai mặt|In hai mặt|Print on both sides|Two-sided|Duplex)\s*:?$'
  if (!$Edge) {
    $printer = Wait-For 'ô Máy in' { Get-RetailPrintField $Window $printerLabel }
    Set-RetailChoice $Window $printer $printerNamePattern
    $copies = Wait-For 'ô Số bản' { Get-RetailPrintField $Window $copiesLabel -Edit }
    if ((Get-UiValue $copies) -ne '1') { [SepIntakeEngine]::SetEditDirectOrType($Window,[IntPtr]$copies.Current.NativeWindowHandle,'1') }
    $duplex = Wait-For 'ô In trên cả hai mặt' { Get-RetailPrintField $Window $duplexLabel }
    Set-RetailChoice $Window $duplex $longEdgePattern
    if ((Get-UiValue $printer) -notmatch $printerNamePattern -or (Get-UiValue $copies) -ne '1' -or (Get-UiValue $duplex) -notmatch $longEdgePattern) {
      throw 'Không xác nhận được máy in HP, 1 bản và lật cạnh dài.'
    }
    return
  }
  $printer = Wait-For 'ô Máy in' { Get-Control $Window $printerLabel 'ComboBox' } 7
  Set-Choice $Window $printer $printerNamePattern 'máy HP M207-M212'
  $copies = Wait-For 'ô Số bản' { Get-Control $Window $copiesLabel 'Edit|Spinner' } 7
  if ((Get-UiValue $copies) -ne '1') {
    $value = $null
    if (!$copies.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$value) -or $value.Current.IsReadOnly) { throw 'Không đặt được số bản in.' }
    $value.SetValue('1')
  }
  $duplex = Wait-For 'ô In trên cả hai mặt' { Get-Control $Window $duplexLabel 'ComboBox' } 7
  Set-Choice $Window $duplex $longEdgePattern 'Lật theo cạnh dài' -VerifyItem
  if ((Get-UiValue $printer) -notmatch $printerNamePattern -or (Get-UiValue $copies) -ne '1') {
    throw 'Không xác nhận được máy in, 1 bản và chế độ lật cạnh dài.'
  }
}

function Get-NewSepWindow([IntPtr[]]$Before, [string]$Title) {
  foreach ($w in [SepIntakeEngine]::GetTopWindows($sep.Id)) {
    if ($w -ne $main -and $w -notin $Before -and [SepIntakeEngine]::GetText($w).Trim() -match $Title) { $w; return }
  }
}

function Find-ExactSale([IntPtr]$Grid) {
  $data = [SepIntakeEngine]::ReadGridAll($Grid, 250)
  $column = [Array]::IndexOf($data.Headers, 'Số phiếu')
  $nameColumn = [Array]::IndexOf($data.Headers, 'Tên hàng')
  if ($column -lt 0 -or $nameColumn -lt 0) { return }
  for ($i = 0; $i -lt $data.Rows.Count; $i++) {
    $row = $data.Rows[$i]
    if ($row.Length -gt [Math]::Max($column,$nameColumn) -and $row[$column].Trim() -ieq $BillCode -and $row[$nameColumn].Trim() -ieq $ProductName) {
      return @{ grid = $Grid; row = $i; column = $column }
    }
  }
}

function Get-EdgeWindows {
  foreach ($process in Get-Process -Name msedge -ErrorAction SilentlyContinue) {
    [SepIntakeEngine]::GetTopWindows($process.Id) | Where-Object { [SepIntakeEngine]::GetCls($_) -eq 'Chrome_WidgetWin_1' -and [SepIntakeEngine]::GetText($_) }
  }
}

function Get-VatFiles {
  $directory = Join-Path $env:APPDATA 'VNPTemps'
  if (Test-Path -LiteralPath $directory -PathType Container) {
    Get-ChildItem -LiteralPath $directory -File -Filter '*.pdf' | Where-Object { $_.Name -imatch $vatPattern }
  }
}

function Get-PdfTab([IntPtr]$Window, [string]$FileName) {
  $name = [regex]::Escape([IO.Path]::GetFileNameWithoutExtension($FileName))
  $tabs = @(Get-Ui $Window "^$name(?:\.pdf)?(?:\s.*)?$" 'TabItem' -IncludeOffscreen)
  if ($tabs.Count -eq 1) { return $tabs[0] }
}

function Test-EdgeAddress([IntPtr]$Window, [IO.FileInfo]$File) {
  $addr = @(Get-Ui $Window 'Address and search bar|Thanh địa chỉ' 'Edit')
  foreach ($field in $addr) {
    $value = [string](Get-UiValue $field)
    $uri = $null
    if ([uri]::TryCreate($value, [UriKind]::Absolute, [ref]$uri) -and $uri.IsFile -and $uri.LocalPath -ieq $File.FullName) { return $true }
  }
  return $false
}

function Open-EdgePrint([IntPtr]$Window, [IO.FileInfo]$File) {
  $label = '^(?:Printer|Destination|Máy in)$'
  for ($attempt = 0; $attempt -lt 2; $attempt++) {
    if (Get-Control $Window $label 'ComboBox') { return }
    [SepIntakeEngine]::ForceFg($Window)
    if (!(Test-EdgeAddress $Window $File)) {
      $productTab = Wait-For 'tab PDF VAT sản phẩm' { Get-PdfTab $Window $File.Name } 5
      Click-Ui $Window $productTab
      [void](Wait-For 'địa chỉ đúng của PDF VAT' { Test-EdgeAddress $Window $File } 5)
    }
    if ([SepIntakeEngine]::GetForegroundWindow() -ne $Window) {
      throw 'Không còn đứng đúng tab PDF VAT sản phẩm.'
    }
    $viewerPrint = Wait-For 'nút In PDF trong Edge' {
      Get-Ui $Window '^(?:In|Print)\s*\(Ctrl\s*\+\s*P\)$' 'Button' | Where-Object { $_.Current.AutomationId -eq 'print' -and $_.Current.IsEnabled } | Select-Object -First 1
    }
    if ($attempt -eq 0) { Click-Ui $Window $viewerPrint }
    else { [System.Windows.Forms.SendKeys]::SendWait('^p') }
    try {
      [void](Wait-For 'bảng cài đặt in Edge' { Get-Control $Window $label 'ComboBox' } 7)
      return
    } catch {
      if ($attempt -eq 1) { throw }
    }
  }
}

function Write-PrintProgress([int]$Step, [string]$Message) {
  if (!$env:SEP_PROGRESS_FILE) { return }
  try {
    [IO.File]::WriteAllText($env:SEP_PROGRESS_FILE, "$Step|9|$Message", [Text.UTF8Encoding]::new($false))
  } catch { }
}

Write-PrintProgress 1 'Đang xác minh số phiếu và sản phẩm' 
$result = [ordered]@{ ok = $false; deliverySubmitted = $false; vatSubmitted = $false; stage = 'Xác minh phiếu'; error = '' }
$printerNamePattern = '\bHP\s+(?:LaserJet\s+)?M207[\s–-]*M212\b'
$longEdgePattern = 'lật theo cạnh dài|flip on long edge|long[- ]edge(?: binding)?'
try {
  $BillCode = $BillCode.Trim().ToUpperInvariant()
  $ProductName = $ProductName.Trim()
  if ($BillCode -notmatch '^SP\.[A-Z0-9]+\.\d{2}\.\d{2}\.\d{5,10}$' -or !$ProductName) { throw 'Cần số phiếu bán SP và tên sản phẩm đã khớp trên SEP.' }
  if (!$InspectOnly -and @(Get-Printer | Where-Object Name -Match $printerNamePattern).Count -ne 1) { throw 'Cần đúng một máy in HP M207-M212 trên Windows.' }
  $vatPattern = '^TheHien_\d+_(?:[A-Z0-9]+\.)*' + [regex]::Escape($BillCode) + '\.pdf$'
  $sep = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Sort-Object StartTime -Descending | Select-Object -First 1
  if (!$sep) { throw 'Hãy mở SEP trên máy tính.' }
  $main = [SepIntakeEngine]::FindMainWindow($sep.Id)
  if ($main -eq [IntPtr]::Zero) { throw 'Không thấy cửa sổ chính của SEP.' }
  [void](Dismiss-BlockingSepDialogs $main)
  [SepIntakeEngine]::ForceFg($main)
  if (![SepIntakeEngine]::ActivateTab($main, 'Tra cứu khách hàng', $true)) {
    if (![SepIntakeEngine]::OpenFromNavBar($main, 'KHÁCH HÀNG', '', 'Tra cứu khách hàng')) { throw 'Không mở được Tra cứu khách hàng.' }
  }
  [void][SepIntakeEngine]::ActivateTab($main, 'MUA HÀNG', $true)
  $grid = [SepIntakeEngine]::FindGridWithHeader($main, 'Số phiếu')
  $sale = if ($grid -ne [IntPtr]::Zero) { Find-ExactSale $grid }
  if (!$sale) {
    $p = $BuyerPhone -replace '\D',''
    if ($p -match '^84\d{9}$') { $p = '0' + $p.Substring(2) }
    if ($p -notmatch '^0\d{9}$') { $p = '' }
    if (!$p -and !$Serial) { throw 'Thiếu SĐT người mua hoặc S/N để tìm lại phiếu.' }
    $phone = [SepIntakeEngine]::FindInputByLabel($main, 'Số điện thoại', 'EDIT')
    $imei = [SepIntakeEngine]::FindInputByLabel($main, 'IMEI', 'EDIT')
    $lookup = [SepIntakeEngine]::FindButtonByText($main, 'Tra cứu')
    if ($phone -eq [IntPtr]::Zero -or $lookup -eq [IntPtr]::Zero -or (!$p -and $imei -eq [IntPtr]::Zero)) { throw 'Không thấy đủ ô tra cứu khách hàng.' }
    if ($grid -ne [IntPtr]::Zero) { [SepIntakeEngine]::ClearGridSubSearchBox($main, $grid) }
    [SepIntakeEngine]::SetEditDirectOrType($main, $phone, $p)
    if ($imei -ne [IntPtr]::Zero) { [SepIntakeEngine]::SetEditDirectOrType($main, $imei, $(if (!$p) { $Serial } else { '' })) }
    [SepIntakeEngine]::ClickCenter($lookup)
    $sale = Wait-For 'dòng khớp chính xác số phiếu và sản phẩm' {
      $g = [SepIntakeEngine]::FindGridWithHeader($main, 'Số phiếu')
      if ($g -ne [IntPtr]::Zero) { Find-ExactSale $g }
    } 8
  }

  $result.stage = 'Mở hóa đơn bán lẻ'
  Write-PrintProgress 2 'Mở hóa đơn bán lẻ'
  $before = @([SepIntakeEngine]::GetTopWindows($sep.Id))
  [SepIntakeEngine]::ForceFg($main)
  if (![SepPrintDesktop]::OpenBillCell($main,$sale.grid,$sale.row,$sale.column,$BillCode)) { throw 'Dòng đúng phiếu đang ngoài vùng nhìn thấy. Hãy lọc bảng Mua hàng theo mã phiếu.' }
  $retail = Wait-For 'cửa sổ Hóa đơn bán lẻ' { Get-NewSepWindow $before '^H[oóòọỏõ][aáàảãạ] đơn bán lẻ$' }
  [void](Wait-For 'sản phẩm trên hóa đơn vừa mở' {
    $g = [SepIntakeEngine]::FindGridWithHeader($retail,'Tên hàng')
    if ($g -ne [IntPtr]::Zero) {
      $r = [SepIntakeEngine]::ReadGridAll($g,100)
      $n = [Array]::IndexOf($r.Headers,'Tên hàng')
      if ($n -ge 0) { $r.Rows | Where-Object { $_.Length -gt $n -and $_[$n].Trim() -ieq $ProductName } | Select-Object -First 1 }
    }
  })

  $result.stage = 'Mở phiếu giao hàng'
  Write-PrintProgress 3 'Mở phiếu giao hàng'
  $before = @([SepIntakeEngine]::GetTopWindows($sep.Id))
  $button = Wait-For 'nút In A4 của hóa đơn bán lẻ' { Get-Control $retail '^(?:In A4|In)$' 'Button|Pane' }
  Click-Ui $retail $button
  $report = Wait-For 'cửa sổ xem trước phiếu giao hàng' {
    foreach ($w in [SepIntakeEngine]::GetTopWindows($sep.Id)) {
      if ($w -notin $before -and [SepPrintDesktop]::HasReportToolbar($w)) { $w; break }
    }
  }
  $before = @([SepIntakeEngine]::GetTopWindows($sep.Id))
  [SepIntakeEngine]::ForceFg($report)
  if ('Clicked' -notin [SepPrintDesktop]::ReportCommands($report,$true)) { throw 'Không tìm thấy lệnh In trên thanh công cụ của phiếu giao hàng.' }
  $dialog = Wait-For 'hộp thoại In' { Get-NewSepWindow $before '^(?:In|Print)$' }

  $result.stage = 'Cài đặt in phiếu giao hàng'
  Write-PrintProgress 4 'Cài đặt in phiếu giao hàng'
  Set-PrintOptions $dialog
  if ($InspectOnly) {
    $cancel = Wait-For 'nút Hủy in phiếu mẫu' { Get-Control $dialog '^(?:Hủy|Cancel)$' 'Button|Pane' }
    Click-Ui $dialog $cancel
    [void][SepPrintDesktop]::PostMessage($report, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    [void](Wait-For 'cửa sổ xem trước phiếu mẫu đóng' { $report -notin @([SepIntakeEngine]::GetTopWindows($sep.Id)) })
  } else {
    $button = Wait-For 'nút gửi in phiếu giao hàng' { Get-Control $dialog '^(?:In|Print)$' 'Button|Pane' }
    $result.stage = 'Gửi in phiếu giao hàng'
    Write-PrintProgress 5 'Gửi in phiếu giao hàng'
    $result.deliverySubmitted = $true
    Click-Ui $dialog $button
    $confirmState = @{ lastAttempt = [datetime]::MinValue; tries = 0; dialogGoneAt = [datetime]::MinValue }
    [void](Wait-For 'phiếu giao hàng in xong' {
      $topWins = @([SepIntakeEngine]::GetTopWindows($sep.Id))
      $warning = Get-NewSepWindow $before '^(?:Đang in|Printing)$'
      if ($warning) {
        $confirmState.dialogGoneAt = [datetime]::MinValue
        $yes = Get-Control $warning '^&?(?:Có|Yes)$' 'Button|Pane'
        $elapsedMs = ([datetime]::Now - $confirmState.lastAttempt).TotalMilliseconds
        if ($yes -and $elapsedMs -ge 650) {
          $confirmState.lastAttempt = [datetime]::Now
          $confirmState.tries++
          try { [SepIntakeEngine]::ForceFg($warning) } catch {}
          Start-Sleep -Milliseconds 120
          $invoked = $false
          try {
            $inv = $null
            if ($yes.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$inv)) {
              $inv.Invoke()
              $invoked = $true
            }
          } catch {}
          if (!$invoked) {
            try { Click-Ui $warning $yes } catch {}
          }
          if ($confirmState.tries -ge 2) {
            try { [System.Windows.Forms.SendKeys]::SendWait('{ENTER}') } catch {}
          }
        }
      } else {
        $dialogStillOpen = ($dialog -in $topWins)
        if (!$dialogStillOpen) {
          if ($report -notin $topWins) { return $true }
          if ($confirmState.dialogGoneAt -eq [datetime]::MinValue) {
            $confirmState.dialogGoneAt = [datetime]::Now
          } elseif (([datetime]::Now - $confirmState.dialogGoneAt).TotalMilliseconds -ge 700) {
            # Print job dispatched; close print preview cleanly if SEP leaves it open
            [void][SepPrintDesktop]::PostMessage($report, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
          }
        }
      }
      if ($report -notin @([SepIntakeEngine]::GetTopWindows($sep.Id))) { return $true }
    } 20)
  }

  $result.stage = 'Mở hóa đơn VAT của sản phẩm'
  Write-PrintProgress 6 'Mở hóa đơn VAT của sản phẩm'
  [void](Dismiss-BlockingSepDialogs $retail)
  [SepIntakeEngine]::ForceFg($retail)
  $tab = Get-Control $retail '^H[oóòọỏõ][aáàảãạ] đơn VAT$' 'TabItem|Button|Pane'
  if ($tab) { Click-Ui $retail $tab }
  elseif (![SepPrintDesktop]::ClickVatTab($retail)) { throw 'Không xác định được tab Hóa đơn VAT trên cửa sổ SEP.' }
  $printVat = Wait-For 'nút Bản thể hiện' { Get-Control $retail '^Bản thể(?: hiện)?$' 'Button|Pane' }
  [void](Wait-For 'dòng sản phẩm của hóa đơn VAT' {
    $g = [SepIntakeEngine]::FindGridWithHeader($retail, 'Tên sản phẩm')
    if ($g -ne [IntPtr]::Zero) {
      $vatRows = [SepIntakeEngine]::ReadGridAll($g,100)
      $nameIndex = [Array]::IndexOf($vatRows.Headers, 'Tên sản phẩm')
      if ($nameIndex -ge 0) {
        foreach ($row in $vatRows.Rows) {
          if ($row.Length -gt $nameIndex -and $row[$nameIndex].Trim() -and $row[$nameIndex] -notmatch '^\s*(?:Phí giao hàng|Phí vận chuyển|Shipping fee|Delivery fee)\b') { return $true }
        }
      }
    }
  })
  $known = @{}
  foreach ($f in Get-VatFiles) { $known[$f.Name] = $f.LastWriteTimeUtc.Ticks }
  $oldTabs = @{}
  foreach ($w in Get-EdgeWindows) {
    $oldTabs[$w.ToInt64()] = @(Get-Ui $w '.*' 'TabItem' -IncludeOffscreen | ForEach-Object { $_.GetRuntimeId() -join ',' })
  }
  Click-Ui $retail $printVat
  Start-Sleep -Milliseconds 350
  $pdf = Wait-For 'PDF VAT sản phẩm đúng mã phiếu vừa tạo' {
    $files = @(Get-VatFiles | Where-Object { $_.Name -notmatch '(?:_|\.)FEE\.' -and (!$known.ContainsKey($_.Name) -or $known[$_.Name] -ne $_.LastWriteTimeUtc.Ticks) })
    if ($files.Count -gt 1) { throw 'Có nhiều bản VAT sản phẩm cùng mã, cần kiểm tra trên SEP.' }
    if ($files.Count -eq 1) { $files[0] }
  } 12
  $edge = Wait-For 'tab Edge chứa PDF VAT sản phẩm' {
    foreach ($w in Get-EdgeWindows) { if (Get-PdfTab $w $pdf.Name) { $w; break } }
  } 12
  # Only wait for a separate FEE PDF tab if a FEE file actually exists for this bill.
  $feeName = $pdf.Name -replace '^(TheHien_\d+_)', '${1}FEE.'
  $hasFeeFile = @(Get-VatFiles | Where-Object { $_.Name -ieq $feeName }).Count -gt 0
  if ($hasFeeFile) {
    $tabsWait = [Diagnostics.Stopwatch]::StartNew()
    do {
      if (Get-PdfTab $edge $feeName) { break }
      Start-Sleep -Milliseconds 120
    } while ($tabsWait.Elapsed.TotalSeconds -lt 2.5)
  } else {
    Start-Sleep -Milliseconds 200
  }
  $result.stage = 'Cài đặt in hóa đơn VAT'
  Write-PrintProgress 7 'Cài đặt in hóa đơn VAT'
  Open-EdgePrint $edge $pdf
  Set-PrintOptions $edge -Edge
  # Edge hides the address bar from UI Automation while its print pane is active.
  $exactWindowTitle = '^' + [regex]::Escape($pdf.Name) + '(?:\s|$)'
  if (!(Test-EdgeAddress $edge $pdf) -and [SepIntakeEngine]::GetText($edge).Trim() -notmatch $exactWindowTitle) {
    throw 'Không xác nhận được Edge vẫn đang in PDF sản phẩm.'
  }
  if ($InspectOnly) {
    $cancel = Wait-For 'nút Hủy in VAT mẫu' { Get-Control $edge '^(?:Hủy|Cancel)$' 'Button' }
    Click-Ui $edge $cancel
  } else {
    $button = Wait-For 'nút gửi in VAT' { Get-Control $edge '^(?:In|Print)$' 'Button' }
    $result.stage = 'Gửi in hóa đơn VAT'
    Write-PrintProgress 8 'Gửi in hóa đơn VAT'
    $result.vatSubmitted = $true
    Click-Ui $edge $button
  }
  [void](Wait-For 'bảng in Edge đóng sau khi gửi lệnh' { !(Get-Control $edge '^(?:Printer|Destination|Máy in)$' 'ComboBox') } 15)

  $result.stage = 'Quay lại Tra cứu khách hàng'
  Write-PrintProgress 9 'Quay lại Tra cứu khách hàng'
  [SepIntakeEngine]::ForceFg($edge)
  $billFiles = @(Get-VatFiles | Where-Object { $_.Name -in @($pdf.Name,$feeName) })
  foreach ($f in $billFiles) {
    $pdfTab = Get-PdfTab $edge $f.Name
    if ($pdfTab -and ($pdfTab.GetRuntimeId() -join ',') -notin $oldTabs[$edge.ToInt64()]) {
      Click-Ui $edge $pdfTab
      [void](Wait-For 'đường dẫn tab hóa đơn cần đóng' { Test-EdgeAddress $edge $f } 5)
      if ([SepIntakeEngine]::GetForegroundWindow() -ne $edge) { throw 'Edge không còn là cửa sổ đang thao tác.' }
      [System.Windows.Forms.SendKeys]::SendWait('^w')
      if ($edge -notin @(Get-EdgeWindows)) { break }
    }
  }
  [void][SepPrintDesktop]::PostMessage($retail, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
  [void](Wait-For 'hóa đơn bán lẻ đóng' { $retail -notin @([SepIntakeEngine]::GetTopWindows($sep.Id)) })
  [SepIntakeEngine]::ForceFg($main)
  $result.ok = $true
  $result.stage = if ($InspectOnly) { 'Đã kiểm tra thiết lập hai giấy tờ mà không gửi lệnh in' } else { 'Đã gửi phiếu giao hàng và hóa đơn VAT đến máy in' }
} catch {
  $result.error = $_.Exception.Message
}
$result | ConvertTo-Json -Compress
