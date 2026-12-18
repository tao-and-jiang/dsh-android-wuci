# DSH 手机端 APK（开源版 · 2.1.0-wuci）

安卓端的 DeepSeek Harness 壳：自带 DSH 内核（0.3.0-rc.2），也可连你电脑上的 DSH。

## 📥 下载

去本仓库的 **Releases** 页面下载 `DSH-android-NN.apk`（约 310MB——GitHub 不让把大文件放仓库里，所以走 Release 附件）。

安装后请看下面的「使用说明」。

---

## 使用说明

把电脑上的 **DeepSeek Harness（DSH）** 搬到手机上：装这个 App，手机就能用 DSH。

两个用法，任选：

- **A. 只用手机本地 DSH** —— 装上、打开就能用（App 自带 DSH 内核）
- **B. 连你电脑上的 DSH** —— 电脑开着 DSH，手机连过去用同一套（同一个会话/工作区）

---

## 【给 AI agent 的速查】如果你是被叫来帮忙装的，照这个做

> 目标：让手机访问到电脑 DSH 的 web 端口，然后在 App「切换客户端」里填「地址 + token」。

**先说端口（关键）**：手机 App 只认 `:57577`（白名单写死）。统一做法：

- 电脑 DSH 实际在 `127.0.0.1:<实际端口>`（**DSH 桌面版每次启动端口都会变**；`dsh --profile web` 默认 3080）
- 用 portproxy 把 `IP:57577` 转到 `127.0.0.1:<实际端口>`
- 手机上永远填 `IP:57577`

0. 找 `<实际端口>` 和 `<TOKEN>`：DSH 启动时终端/日志会打印
   ```
   dsh web: http://127.0.0.1:<实际端口>/?token=<TOKEN>
   ```
   `<TOKEN>` 是 43 位字符串。找不到这行：跑一次 `dsh --profile web`（默认 3080）看它打印的
1. 取电脑地址 `IP`：`ipconfig` 看 IPv4（同 WiFi），或 `tailscale ip -4`（Tailscale）。**不要用 127.0.0.1**
2. 管理员执行（把 57577 转到 DSH 的实际端口）：
   ```
   netsh interface portproxy add v4tov4 listenaddress=IP listenport=57577 connectaddress=127.0.0.1 connectport=<实际端口>
   ```
3. 放行防火墙（一般不用——DSH 桌面版已带 `deepseek harness.exe` 入站规则；不确定就跳过）：
   ```
   netsh advfirewall firewall add rule name="DSH web 57577" dir=in action=allow protocol=TCP localport=57577
   ```
4. 在 `%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml` 里加（已有 `- id: connection` 就只往里补一行）：
   ```yaml
   - id: connection
     config:
       trustedHosts:
         - IP:57577
         - 127.0.0.1:57577
         - localhost:57577
   ```
5. 重启 DSH
6. 验证：`curl -s -o NUL -w "%{http_code}" http://IP:57577/` → 应是 303/302/200/401（**403 = trustedHosts 没生效；连不上 = portproxy/防火墙/地址不对**）
7. 手机：装 APK → 打开 → 左下角头像 →「切换客户端」→ 填 `IP:57577` + `<TOKEN>` → 连接
8. 可选：不想手填 token → 跑附件的 `dsh-token-svc.public.ps1 -Bind IP -DshPort <实际端口>`（监听 57578），手机自动取 token

> 装了电脑端插件（见「三点五」）的话：上面的第 2、4 步（portproxy、trustedHosts）和 token 服务（第 8 步）都由插件自动完成，只需要装插件 + 重启 DSH，然后手机直接填 `IP:57577` 连接。

---

## 一、装 App

1. 装 `DSH-android-NN.apk`
2. 打开 → 按引导给权限（存储 / 通知 / 悬浮窗 / 电池 / 无障碍 / Shizuku / root —— 用到才给）
3. **第一次打开要解压内核，约 1 分钟**，耐心等
4. 进到 DSH 界面 → 用手机本地 DSH，直接用

---

## 二、连电脑上的 DSH

### 第 0 步：拿到「DSH 的实际端口」和「token」

电脑 DSH 启动时会打印一行：

```
dsh web: http://127.0.0.1:<实际端口>/?token=<43 位字符串>
```

- `<实际端口>` 是 DSH 网页真正在听的端口。**桌面版每次启动这个端口都会变**（不是固定的）；`dsh --profile web` 默认 3080
- `<43 位字符串>` 就是 token
- 找不到这行？跑一次 `dsh --profile web` 让它打印

### 第 1 步：电脑上准备（就两件事）

**先确定「电脑地址 IP」**：

- 手机和电脑在**同一个 WiFi**：电脑的局域网 IP（cmd 里 `ipconfig` 看「IPv4 地址」，例如 `192.168.1.10`）
- 或者**两边都装 Tailscale**（同一个账号）：电脑的 Tailscale 地址（`100.x.x.x`）

> 下面写 `<IP>` 和 `<实际端口>` —— 换成你的实际值。**手机里填的端口固定是 57577**。

#### ① 把 57577 转到 DSH 的实际端口

**管理员身份**打开 cmd：

```
netsh interface portproxy add v4tov4 listenaddress=<IP> listenport=57577 connectaddress=127.0.0.1 connectport=<实际端口>
```

再放行防火墙（同样管理员 cmd；**一般不需要**——DSH 桌面版已带 `deepseek harness.exe` 入站允许，跳过也行）：

```
netsh advfirewall firewall add rule name="DSH web 57577" dir=in action=allow protocol=TCP localport=57577
```

#### ② 让 DSH 认这个地址

打开记事本，编辑（没有就新建）：

```
%USERPROFILE%\.dsh\profiles\desktop\cordis.patch.yml
```

在**文件末尾**加（`<IP>` 换成实际地址；端口固定写 `57577`）：

```yaml
- id: connection
  config:
    trustedHosts:
      - <IP>:57577
      - 127.0.0.1:57577
      - localhost:57577
```

> ⚠️ 如果文件里已经有 `- id: connection` 这一段，**别重复加**，只在那段的 `trustedHosts:` 下面补一行 `- <IP>:57577`。
> 保存 → **重启 DSH**。
> ⚠️ 重启 DSH 后实际端口若变了，**只需重做 ①**（把 `connectport` 改成新的实际端口）；② 不用再动。

#### ③ 验证通没通（1 秒）

手机浏览器开 `http://<IP>:57577/`：

- 看到标题是「连接到此 Host」的页面 → ✅ 通了
- 打不开 → 回看 ①（portproxy / 防火墙 / 地址）
- 看到 403 → 回看 ②（trustedHosts）

### 第 2 步：手机上填

**左下角头像 →「切换客户端」→ 弹「连接电脑 DSH」：**

| 字段 | 填什么 |
|---|---|
| 电脑地址（host:port） | `<IP>:57577`，例如 `192.168.1.10:57577` |
| 访问令牌（或整条带 token 的链接） | `<TOKEN>`，或 `http://<IP>:57577/?token=<TOKEN>` 整条链接 |

填好 → 点「连接」→ 进电脑 DSH。

**想回手机本地的 DSH**：按手机的系统返回键。

> DSH 重启后 token 会变 → 需要重新粘一次。嫌麻烦 → 看下面「token 服务」。

---

## 三、可选：不用每次手填 token —— token 服务

电脑上跑 `dsh-token-svc.public.ps1`（Windows + PowerShell 7，命令 `pwsh`）：

```
pwsh -File dsh-token-svc.public.ps1 -Bind <IP> -DshPort <实际端口>
```

- `-Bind` 必填：和上面一样的 `<IP>`
- `-DshPort <实际端口>`：DSH 的端口。默认 **3080**；你的不是 3080 就传 `<实际端口>`
- `-Port 57578`：token 服务自己的端口（默认）
- 它扫 DSH 进程内存找 token，在 57578 上开 HTTP：`/dsh-token`（给 token）、`/check?token=X`（`ok`/`bad`）、`/health`
- 有它：手机**自动**去 `http://IP:57578/dsh-token` 拿 token

**防火墙放行 57578**（管理员 cmd）：

```
netsh advfirewall firewall add rule name="DSH token 57578" dir=in action=allow protocol=TCP localport=57578
```

> 不跑也能用：对话框里手填 token。只是**每次点「切换客户端」都会弹一次框**（客户端靠 57578 的 `/check` 验 token，没服务就验不了）。
> ⚠️ 重启 DSH 后它端口变了 → 记得用新的 `-DshPort` 重开这个脚本。
> 💡 更省事的是「三点五」的桥插件：端口自动对齐、token 自动给、trustedHosts 自动加（装了这个就不用本节脚本了）。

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

---

## 三点五、电脑端一键插件 dsh-phone-bridge（可选，Windows）

装上它，手机连电脑 DSH 需要的**电脑端三件事全自动**：

- **端口对齐**：从 DSH 读当前网页端口，把 `<你的地址>:57577 → 127.0.0.1:<实际端口>` 的转发对齐；DSH 重启换了端口也自动跟上（每 3 秒核对）
- **token 服务**：在 `<你的地址>:57578` 上提供 `/dsh-token`、`/check?token=`、`/health`，手机自动取 token
- **来客白名单**：激活时自己把 `<你的地址>:57577` 加进 DSH 的 `connection.trustedHosts` → **不用改 `cordis.patch.yml`**

装了它之后：**不用敲 netsh、不用改 trustedHosts、不用找 token**。手机里填 `<你的地址>:57577` 就能连。

### 安装

文件在本仓库 `plugin/` 目录（`index.js`、`scan-token.ps1`、`package.json`、`cordis.patch.yml`、`icon.svg`）；仓库根目录还有一键脚本 `install.ps1`。
也可以直接在 **Releases** 里下载 `dsh-phone-bridge-plugin-1.0.1.zip`（解压出来就是 `plugin/` 目录）。

**方式 A —— 一键脚本（推荐，最省事）**：管理员身份在仓库目录运行

```
powershell -ExecutionPolicy Bypass -File install.ps1
```

它做：拷插件到 `~\.dsh\plugins\dsh-phone-bridge\` → 建 junction → 在 profile 的 `package.json` 里登记 → （保险）也把 trustedHosts 写进 `cordis.patch.yml` → 防火墙放行 57577/57578。跑完**重启 DSH**。

**方式 B —— DSH 自己的插件页装**：DSH 插件页 → 添加插件 → 选 `plugin/` 这个目录（DSH 会自己装好）→ 重启 DSH。
（若报 pnpm/运行时缺失，就用方式 A。）

**方式 C —— 手工 3 步兜底**：拷 5 个文件到 `~\.dsh\plugins\dsh-phone-bridge\` → `mklink /J` 到 `~\.dsh\profiles\desktop\node_modules\@local\dsh-phone-bridge` → 改 profile `package.json` 的 `dependencies`（`link:` 指向它）和 `dsh.profile.bundles`（加 `@local/dsh-phone-bridge`）→ 重启 DSH。

验证：浏览器开 `http://<你的地址>:57578/health` 返回 `ok` → 插件起来了。

### 地址（bind）怎么定

插件自己挑：**优先 Tailscale 地址（100.64.x.x）**，没有就挑局域网 IP（192.168.x / 10.x / 172.16-31）。
想手动指定：在插件目录里放一个 `config.json`：

```json
{"bind":"192.168.1.10"}
```

重启 DSH。（手机里就填这个地址的 `:57577`。）

### 注意

- Windows only；DSH 要以管理员身份跑（netsh 要权限）
- 防火墙一般不用管（DSH 桌面版自带 `deepseek harness.exe` 入站允许）；`install.ps1` 里那两条是保险
- 有了插件就不用跑 `dsh-token-svc.public.ps1` 了（二选一）
- 如果 `health` 打不开：看看 DSH 日志里有没有 `[phone-bridge]` 的字样（没 bind 地址会提示）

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
| **403 Host not allowed** | `trustedHosts` 里没有这个地址。装了插件的话：确认插件活着（`/health`=ok）并重启过 DSH；没装插件 → 第二节 ② |
| 手机连不上电脑 | 同一 WiFi / 同一 Tailscale？防火墙放 57577 没？地址是不是 `IP:57577`？ |
| 重启 DSH 后连不上 | DSH 每次重启会换实际端口。装了插件 → 自动对齐（等几秒，看 `/health`）；没装 → 重做第二节 ① |
| token 老要重填 | 装插件（三点五，推荐）或跑第三节的 token 服务 |
| 第一次打开很慢 | 正常，在解压内核 |

---

## 附：端口到底是几？

- **手机 App 里填的（对外）**：永远是 **57577** —— App 的白名单只认这个端口，写别的会被当外链。
- **DSH 网页实际在听的**：看它打印的 `http://127.0.0.1:<实际端口>/`。**桌面版每次启动都会变**（我们的实例今天是 57577 → 重启后变成 60085）；`dsh --profile web` 默认 3080。
- portproxy 的活儿就是把这俩对上：`listenport=57577` → `connectport=<实际端口>`。
