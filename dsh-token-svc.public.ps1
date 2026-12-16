# dsh-token-svc.public.ps1 - 把当前 DSH 的登录 token 提供给手机端（开源版）
# 用法: pwsh -File dsh-token-svc.public.ps1 -Bind <电脑IP> [-Port 57578] [-DshPort 3080]
#   例:  pwsh -File dsh-token-svc.public.ps1 -Bind 192.168.1.10
# GET /dsh-token  -> plain text token (43-char base64url from the DSH process memory)
# Read-only: scans DSH process memory + tries ?token= to validate.
param([int]$Port = 57578, [string]$Bind = '', [int]$DshPort = 3080)
if (-not $Bind) { Write-Output '用法: pwsh -File dsh-token-svc.public.ps1 -Bind <电脑IP> [-Port 57578] [-DshPort 3080]'; exit 1 }
# guard: 如果已经在听（已有实例），就退出，避免重复起
try {
  $ex = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue | Where-Object { $_.LocalAddress -eq $Bind }
  if ($ex) { Write-Output "already listening on ${Bind}:${Port} - exit"; exit 0 }
} catch {}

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

$script:cache = @{ token = $null; at = [datetime]::MinValue }

function Get-DshPid {
  try {
    $c = Get-NetTCPConnection -State Listen -LocalPort $DshPort -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return [int]$c.OwningProcess }
  } catch {}
  return 0
}

function Test-Token([string]$tok) {
  try {
    $req = [System.Net.HttpWebRequest]::Create("http://127.0.0.1:$DshPort/?token=$tok")
    $req.Method = 'GET'
    $req.AllowAutoRedirect = $false
    $req.Timeout = 3000
    $resp = $req.GetResponse()
    $code = [int]$resp.StatusCode
    $resp.Close()
    return ($code -eq 303 -or $code -eq 200)
  } catch {
    try { if ($_.Exception.Response) { return ([int]$_.Exception.Response.StatusCode -eq 303 -or [int]$_.Exception.Response.StatusCode -eq 200) } } catch {}
    return $false
  }
}

function Find-DshToken {
  if ($script:cache.token) {
    if (Test-Token $script:cache.token) { $script:cache.at = Get-Date; return $script:cache.token }
    $script:cache.token = $null
  }
  $pid2 = Get-DshPid
  if ($pid2 -le 0) { return $null }
  $cands = [DshMemScan]::Candidates($pid2)
  # filter token-like: mixed case + digit/underscore/dash
  $f = @()
  foreach ($c in $cands) {
    if ($c -cmatch '[A-Z]' -and $c -cmatch '[a-z]' -and ($c -match '[0-9]' -or $c -match '[-_]')) { $f += $c }
  }
  foreach ($c in $f) {
    if (Test-Token $c) { $script:cache.token = $c; $script:cache.at = Get-Date; return $c }
  }
  return $null
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse($Bind), $Port)
$listener.Start()
Write-Output "dsh-token-svc listening on ${Bind}:${Port}"
while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $stream = $client.GetStream()
    $reader = [System.IO.StreamReader]::new($stream)
    $line = $reader.ReadLine()
    while ($true) { $h = $reader.ReadLine(); if ($null -eq $h -or $h.Length -eq 0) { break } }
    $path = ''
    if ($line -match '^\S+\s+(\S+)') { $path = $Matches[1] }
    $body = ''
    $code = '404 Not Found'
    if ($path.StartsWith('/check')) {
      $tok2 = ''
      $qi = $path.IndexOf('?token=')
      if ($qi -ge 0) { $tok2 = $path.Substring($qi + 7) }
      if ($tok2 -and (Test-Token $tok2)) { $body = 'ok' } else { $body = 'bad' }
      $code = '200 OK'
    } elseif ($path -eq '/dsh-token') {
      $tok = Find-DshToken
      if ($tok) { $body = $tok; $code = '200 OK' } else { $body = 'none'; $code = '503 Service Unavailable' }
    } elseif ($path -eq '/health') { $body = 'ok'; $code = '200 OK' }
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $hdr = "HTTP/1.1 $code`r`nContent-Type: text/plain`r`nContent-Length: $($bytes.Length)`r`nAccess-Control-Allow-Origin: *`r`nConnection: close`r`n`r`n"
    $hb = [Text.Encoding]::ASCII.GetBytes($hdr)
    $stream.Write($hb, 0, $hb.Length)
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
  } catch {
    Write-Output ("err: " + $_.Exception.Message)
  } finally {
    $client.Close()
  }
}
