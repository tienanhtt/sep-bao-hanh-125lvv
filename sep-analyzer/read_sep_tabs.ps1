param(
  [string]$TabFilter = '',
  [int]$MaxRows = 200,
  [string]$OutPath = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer\sep_tabs_dump.json'
)

$ErrorActionPreference = 'Stop'

# Silent background MSAA reader for any open grid in SEP.Shell
# Supports: Bảo hành, Tra cứu khách hàng, Tồn kho hiện hành, Tồn kho hiện hành V2
# NEVER steals focus, NEVER clicks, NEVER sends keys.
$code = @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class SepSilentTabs {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder sb, int n);
    [DllImport("oleacc.dll")] public static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object ppvObject);
    [DllImport("oleacc.dll")] public static extern int AccessibleChildren(Accessibility.IAccessible paccContainer, int iChildStart, int cChildren, [Out] object[] rgvarChildren, out int pcObtained);

    public static List<IntPtr> FindAllGrids(IntPtr mainHwnd) {
        var grids = new List<IntPtr>();
        EnumChildWindows(mainHwnd, (h, l) => {
            var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            string c = cls.ToString();
            if (c.Contains("GridControl") || c.Contains("DataGrid") || c.Contains("UltraGrid") || c.Contains("XtraGrid")) {
                grids.Add(h);
            } else {
                Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
                object o;
                if (AccessibleObjectFromWindow(h, 0xFFFFFFFC, ref iid, out o) == 0 && o != null) {
                    var a = (Accessibility.IAccessible)o;
                    string nm = ""; try { nm = a.get_accName(0) ?? ""; } catch {}
                    if (nm == "Bảng dữ liệu" || nm == "Data Panel" || nm.Contains("Grid")) {
                        grids.Add(h);
                    }
                }
            }
            return true;
        }, IntPtr.Zero);
        return grids;
    }

    public static List<string[]> ReadGridRows(IntPtr gridHwnd, int maxRows) {
        var rows = new List<string[]>();
        Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        object o;
        if (AccessibleObjectFromWindow(gridHwnd, 0xFFFFFFFC, ref iid, out o) != 0 || o == null) return rows;
        var a = (Accessibility.IAccessible)o;
        int n = 0; try { n = a.accChildCount; } catch { return rows; }
        var kids = new object[n]; int got = 0;
        AccessibleChildren(a, 0, n, kids, out got);
        Accessibility.IAccessible dataAcc = null;
        Accessibility.IAccessible headerAcc = null;
        for (int i = 0; i < got; i++) {
            var ka = kids[i] as Accessibility.IAccessible;
            if (ka == null) continue;
            string nm = ""; try { nm = ka.get_accName(0) ?? ""; } catch {}
            if (nm == "Vùng Tiêu đề đầu") headerAcc = ka;
            if (nm == "Vùng Dữ liệu") dataAcc = ka;
        }
        if (headerAcc != null) {
            int hc = 0; try { hc = headerAcc.accChildCount; } catch {}
            var hk = new object[hc]; int hgot = 0;
            AccessibleChildren(headerAcc, 0, hc, hk, out hgot);
            var hdrs = new string[hgot];
            for (int i = 0; i < hgot; i++) {
                var ha = hk[i] as Accessibility.IAccessible;
                string hnm = ""; if (ha != null) { try { hnm = ha.get_accName(0) ?? ""; } catch {} }
                hdrs[i] = hnm.Trim();
            }
            rows.Add(hdrs);
        }
        if (dataAcc == null) return rows;
        int rc = 0; try { rc = dataAcc.accChildCount; } catch {}
        int take = Math.Min(rc, maxRows);
        var rk = new object[take]; int rgot = 0;
        AccessibleChildren(dataAcc, 0, take, rk, out rgot);
        for (int r = 0; r < rgot; r++) {
            var ra = rk[r] as Accessibility.IAccessible;
            if (ra == null) continue;
            string rowStr = ""; try { rowStr = ra.get_accValue(0) ?? ""; } catch {}
            if (rowStr.Length > 0) {
                rows.Add(rowStr.Split(';'));
            }
        }
        return rows;
    }
}
"@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('Accessibility.dll')

$proc = Get-Process -Name 'SEP.Shell' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { Write-Output 'SEP_NOT_RUNNING'; exit 2 }

$grids = [SepSilentTabs]::FindAllGrids($proc.MainWindowHandle)
$result = @()
$idx = 0
foreach ($g in $grids) {
  $rows = [SepSilentTabs]::ReadGridRows($g, $MaxRows)
  if ($rows.Count -gt 0) {
    $idx++
    $result += [ordered]@{
      grid_index = $idx
      row_count  = ($rows.Count - 1)
      headers    = $rows[0]
      sample_row = if ($rows.Count -gt 1) { $rows[1] } else { @() }
    }
  }
}

$json = $result | ConvertTo-Json -Depth 5
[System.IO.File]::WriteAllText($OutPath, $json, [System.Text.UTF8Encoding]::new($false))
Write-Output ("SEP_SILENT_TABS_OK | grids={0} | out={1}" -f $result.Count, $OutPath)
