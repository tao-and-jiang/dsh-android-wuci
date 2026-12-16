param([int]$DshPid = 0)
# dsh-phone-bridge helper: 扫描 DSH 进程内存，输出候选 launch token（每行一个，JS 那边再验证）
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Text;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

public class DshMemScan {
  [StructLayout(LayoutKind.Sequential)]
  public struct MBI {
    public UIntPtr BaseAddress;
    public UIntPtr AllocationBase;
    public uint AllocationProtect;
    public UIntPtr RegionSize;
    public uint State;
    public uint Protect;
    public uint Type;
  }
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool ReadProcessMemory(IntPtr h, UIntPtr addr, byte[] buf, int size, out IntPtr read);
  [DllImport("kernel32.dll")]
  public static extern UIntPtr VirtualQueryEx(IntPtr h, UIntPtr addr, out MBI mbi, UIntPtr len);
  [DllImport("kernel32.dll")]
  public static extern bool CloseHandle(IntPtr h);

  public static List<string> Candidates(int pid) {
    var h = OpenProcess(0x0010 | 0x0400, false, pid);
    if (h == IntPtr.Zero) throw new Exception("OpenProcess failed " + Marshal.GetLastWin32Error());
    var seen = new HashSet<string>();
    var list = new List<string>();
    byte[] buf = new byte[1 << 20];
    byte[] rb = new byte[43];
    ulong addr = 0;
    int run = 0;
    while (true) {
      MBI mbi;
      ulong q = (ulong)VirtualQueryEx(h, (UIntPtr)addr, out mbi, (UIntPtr)Marshal.SizeOf(typeof(MBI))).ToUInt64();
      if (q == 0) break;
      addr = (ulong)mbi.BaseAddress + (ulong)mbi.RegionSize;
      uint p = mbi.Protect;
      bool readable = (p & 0x02) != 0 || (p & 0x04) != 0 || (p & 0x08) != 0 || (p & 0x40) != 0 || (p & 0x80) != 0;
      if (mbi.State != 0x1000 || !readable) continue;
      if ((mbi.Type & 0x1000000) != 0) continue;  // skip MEM_IMAGE (code/dll images)
      ulong baseAddr = (ulong)mbi.BaseAddress;
      ulong regionSize = (ulong)mbi.RegionSize;
      run = 0;
      for (ulong off = 0; off < regionSize; off += (ulong)buf.Length) {
        int toRead = (int)Math.Min((ulong)buf.Length, regionSize - off);
        IntPtr read;
        if (!ReadProcessMemory(h, (UIntPtr)(baseAddr + off), buf, toRead, out read)) { run = 0; continue; }
        int n = (int)read;
        for (int k = 0; k < n; k++) {
          byte b = buf[k];
          bool ok = (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 95 || b == 45;
          if (ok) {
            if (run < 43) rb[run] = b;
            run++;
          } else {
            if (run == 43) {
              string s = Encoding.ASCII.GetString(rb);
              if (seen.Add(s)) list.Add(s);
            }
            run = 0;
          }
        }
      }
    }
    if (run == 43) {
      string s2 = Encoding.ASCII.GetString(rb);
      if (seen.Add(s2)) list.Add(s2);
    }
    CloseHandle(h);
    return list;
  }
}


"@

if ($DshPid -le 0) { exit 2 }
try { $cands = [DshMemScan]::Candidates($DshPid) } catch { exit 3 }
foreach ($c in $cands) {
  if ($c -cmatch '[A-Z]' -and $c -cmatch '[a-z]' -and ($c -match '[0-9]' -or $c -match '[-_]')) { Write-Output $c }
}

