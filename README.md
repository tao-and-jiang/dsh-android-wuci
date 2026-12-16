# DSH 手机端 APK（开源版 · 2.1.0-wuci）

安卓端的 DeepSeek Harness 壳：自带 DSH 内核（0.3.0-rc.2），也可连你电脑上的 DSH。

## 📥 下载

**去本仓库的 **Releases** 页面下载  + "DSH-开源NN.apk" + **（APK 310MB，GitHub 不让放仓库文件里，走 Release 附件）。

安装后请看下面的「使用说明」。

---
# DSH 手机端 APK 使用说明（开源版）

把电脑上的 **DeepSeek Harness（DSH）** 搬到手机上：装这个 App，手机就能用 DSH。

两个用法，任选：

- **A. 只用手机本地 DSH** —— 装上、打开就能用（App 自带 DSH 内核）
- **B. 连你电脑上的 DSH** —— 电脑开着 DSH，手机连过去用同一套（同一个会话/工作区）

---

## 【给 AI agent 的速查】如果你是被叫来帮忙装的，照这个做

> 目标：让手机能访问电脑上的 DSH 的 web 端口，然后在 App「切换客户端」里填「地址 + token」。

**第 0 步：找 `<PORT>` 和 `<TOKEN>`** —— DSH 启动时终端会打印：

```
dsh web: http://127.0.0.1:<PORT>/?token=<TOKEN>
```

- `<PORT>` = 端口。**DSH 默认是 3080**（用户改过 `--port` 的话以打印为准）
- `<TOKEN>` = 那个 43 位字符串

（找不到这行：`dsh --profile web` 会打印；或用下面的 token 服务）

1. 取电脑地址 `IP`：`ipconfig` 看 IPv4（同 WiFi），或 `tailscale ip -4`（Tailscale）。**不要用 127.0.0.1**
2. 管理员执行（转发端口）：
   ```
   netsh interface portproxy add v4tov4 listenaddress=IP listenport=PORT connectaddress=127.0.0.1 connectport=PORT
   ```
3. 放行防火墙：
   ```
   netsh advfirewall firewall add rule name="DSH web" dir=in action=allow protocol=TCP localport=PORT
   ```
4. 在 `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml` 里加（已有 `- id: connection` 就只往里补一行 `- IP:PORT`）：
   ```yaml
   - id: connection
     config:
       trustedHosts:
         - IP:PORT
         - 127.0.0.1:PORT
         - localhost:PORT
   ```
5. 重启 DSH
6. 验证：`curl -s -o NUL -w "%{http_code}" http://IP:PORT/` → 应是 303/302/200/401（**403 = trustedHosts 没生效；连不上 = portproxy/防火墙/地址不对**）
7. 手机：装 APK → 打开 → 左下角头像 →「切换客户端」→ 填 `IP:PORT` + `<TOKEN>` → 连接
8. 可选：不想每次手填 token → 跑附件的 `dsh-token-svc.public.ps1 -Bind IP -DshPort PORT`（监听 57578），手机自动取 token

---

## 一、装 App

1. 装 `DSH-开源NN.apk`
2. 打开 → 按引导给权限（存储 / 通知 / 悬浮窗 / 电池 / 无障碍 / Shizuku / root —— 用到才给）
3. **第一次打开要解压内核，约 1 分钟**，耐心等
4. 进到 DSH 界面 → 用手机本地 DSH，直接用

---

## 二、连电脑上的 DSH

### 第 0 步：拿到「端口」和「token」

电脑 DSH 启动时，窗口/日志里会打印一行：

```
dsh web: http://127.0.0.1:<端口>/?token=<43 位字符串>
```

- **`<端口>`** 就是下面要用的端口。**DSH 默认 3080**；如果你用 `--port` 改过，以这行为准
- **`<43 位字符串>`** 就是 token
- 没有这行？试试 `dsh --profile web` 让它打印，或者看下面的 token 服务（它也会告诉你端口）

### 第 1 步：电脑上准备（就两件事）

**先确定「电脑地址 IP」**：

- 手机和电脑在**同一个 WiFi**：电脑的局域网 IP（cmd 里 `ipconfig` 看「IPv4 地址」，例如 `192.168.1.10`）
- 或者**两边都装 Tailscale**（同一个账号）：电脑的 Tailscale 地址（`100.x.x.x`）

> 下面写 `<IP>` 和 `<PORT>` —— 换成你的实际值。

#### ① 把端口转出来

电脑 DSH 只监听自己的 `127.0.0.1:<PORT>`。要让手机能访问，用**管理员身份**打开 cmd：

```
netsh interface portproxy add v4tov4 listenaddress=IP listenport=PORT connectaddress=127.0.0.1 connectport=PORT
```

再放行防火墙（同样管理员 cmd）：

```
netsh advfirewall firewall add rule name="DSH web" dir=in action=allow protocol=TCP localport=PORT
```

#### ② 让 DSH 认这个地址

打开记事本，编辑（没有就新建）：

```
%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml
```

在**文件末尾**加：

```yaml
- id: connection
  config:
    trustedHosts:
      - IP:PORT
      - 127.0.0.1:PORT
      - localhost:PORT
```

> ⚠️ 如果文件里已经有 `- id: connection` 这一段，**别重复加**，只在那段的 `trustedHosts:` 下面补一行 `- IP:PORT`。
> 保存 → **重启 DSH**。

#### ③ 验证通没通（1 秒）

手机浏览器开 `http://IP:PORT/`：

- 看到标题是「连接到此 Host」的页面 → ✅ 通了
- 打不开 → 回看 ①（portproxy / 防火墙 / 地址）
- 看到 403 → 回看 ②（trustedHosts）

### 第 2 步：手机上填

**左下角头像 →「切换客户端」→ 弹「连接电脑 DSH」：**

| 字段 | 填什么 |
|---|---|
| 电脑地址（host:port） | `IP:PORT`，例如 `192.168.1.10:3080` |
| 访问令牌（或整条带 token 的链接） | `<TOKEN>`，或 `http://IP:PORT/?token=<TOKEN>` 整条链接 |

填好 → 点「连接」→ 进电脑 DSH。

**想回手机本地的 DSH**：按手机的系统返回键。

> DSH 重启后 token 会变 → 需要重新粘一次。嫌麻烦 → 看下面「token 服务」。

---

## 三、可选：不用每次手填 token —— token 服务

电脑上跑 `dsh-token-svc.public.ps1`（Windows + PowerShell 7，命令 `pwsh`）：

```
pwsh -File dsh-token-svc.public.ps1 -Bind IP -DshPort PORT
```

- `-Bind` 必填：和上面一样的 `<IP>`
- `-DshPort <PORT>`：DSH 的端口。默认 **3080**（DSH 默认值）；你的不是 3080 就传 `<PORT>`
- `-Port 57578`：token 服务自己的端口（默认）
- 它扫 DSH 进程内存找 token，在 57578 上开 HTTP：`/dsh-token`（给 token）、`/check?token=X`（`ok`/`bad`）、`/health`
- 有它：手机**自动**去 `http://IP:57578/dsh-token` 拿 token

**防火墙放行 57578**（管理员 cmd）：

```
netsh advfirewall firewall add rule name="DSH token 57578" dir=in action=allow protocol=TCP localport=57578
```

> 不跑也能用：对话框里手填 token。只是**每次点「切换客户端」都会弹一次框**（客户端靠 57578 的 `/check` 验 token，没服务就验不了）。

<details>
<summary>点开看：dsh-token-svc.public.ps1 完整脚本</summary>

```powershell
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

```

</details>

---

## 四、控制台

**左下角头像 →「控制台」**：引擎状态 / 会话管理 / 主题 / 诊断 等。

## 五、时间参考

| 场景 | 耗时 |
|---|---|
| 首次打开（解压内核） | ~60 秒 |
| 冷启动（杀进程后再开） | ~16 秒 |
| 进程还活着（切回前台） | 2~4 秒 |
| 装了新版本后第一次 | ~60 秒 |

## 六、常见问题

| 现象 | 原因 / 怎么办 |
|---|---|
| 打开是「**连接到此 Host**」的 401 页 | token 不对或过期 → 退回本地，重新「切换客户端」填新 token |
| **403 Host not allowed** | `trustedHosts` 没加或没重启 DSH（第二节 ②） |
| 手机连不上电脑 | 同一 WiFi / 同一 Tailscale？防火墙放 `<PORT>` 没？地址带 `:<PORT>` 没？ |
| token 老要重填 | 跑第三节的 token 服务 |
| 第一次打开很慢 | 正常，在解压内核 |

---

## 附：端口到底是几？

DSH 的 web 服务默认端口是 **3080**（`dsh-web-app` 的配置默认值）；桌面版/你自己启动时打印的那行 URL 里就是实际端口。
你自己的 DSH 若被设过 `--port` 或改过配置，就**以它启动打印的那行为准**。
本文所有 `<PORT>` 都要换成那一行的端口号。

