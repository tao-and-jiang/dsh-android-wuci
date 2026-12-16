# install.ps1 - DSH 手机桥接插件一键安装（Windows）
# 做：装插件到 DSH profile、往 cordis.patch.yml 的 trustedHosts 加 <IP>:57577、放行防火墙
# 用法（管理员 PowerShell）:  pwsh -File install.ps1     或   powershell -ExecutionPolicy Bypass -File install.ps1
#   可选: -Bind 192.168.1.10  手动指定给手机用的地址（默认自动挑 Tailscale 100.64.x.x / 局域网 IP）
param([string]$Bind = '')

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pluginSrc = Join-Path $here 'plugin'
if (-not (Test-Path (Join-Path $pluginSrc 'index.js'))) { $pluginSrc = $here }

$dshHome = if ($env:DSH_HOME) { $env:DSH_HOME } else { Join-Path $env:USERPROFILE '.dsh' }
$profileDir = Join-Path $dshHome 'profiles\desktop'
if (-not (Test-Path $profileDir)) { Write-Host "找不到 DSH 桌面 profile: $profileDir - 请先装好并运行过 DSH 桌面版"; exit 1 }

# 1) 选地址
if (-not $Bind) {
  $ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | Select-Object -ExpandProperty IPAddress
  $Bind = ($ips | Where-Object { $_ -match '^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.' } | Select-Object -First 1)
  if (-not $Bind) { $Bind = ($ips | Where-Object { $_ -match '^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)' } | Select-Object -First 1) }
}
if (-not $Bind) { Write-Host '没探测到 Tailscale / 局域网 IP，请用 -Bind 192.168.x.x 指定'; exit 1 }
Write-Host "使用地址: $Bind"

# 2) 拷插件
$dst = Join-Path $dshHome 'plugins\dsh-phone-bridge'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Copy-Item (Join-Path $pluginSrc '*') $dst -Force -Recurse
Write-Host "插件文件 -> $dst"

# 3) junction
$jmDir = Join-Path $profileDir 'node_modules\@local'
New-Item -ItemType Directory -Force -Path $jmDir | Out-Null
$jm = Join-Path $jmDir 'dsh-phone-bridge'
if (-not (Test-Path $jm)) { cmd /c mklink /J "$jm" "$dst" | Out-Null; Write-Host "junction 建好: $jm" } else { Write-Host "junction 已存在" }

# 4) profile package.json
$pkgPath = Join-Path $profileDir 'package.json'
$pkg = Get-Content $pkgPath -Raw | ConvertFrom-Json
if (-not $pkg.dependencies.'@local/dsh-phone-bridge') { $pkg.dependencies | Add-Member -NotePropertyName '@local/dsh-phone-bridge' -NotePropertyValue ("link:" + ($dst -replace '\\','/')) }
if ($pkg.dsh.profile.bundles -notcontains '@local/dsh-phone-bridge') { $pkg.dsh.profile.bundles += '@local/dsh-phone-bridge' }
Copy-Item $pkgPath "$pkgPath.bak-before-phone-bridge" -Force
[IO.File]::WriteAllText($pkgPath, ($pkg | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
Write-Host "package.json 已更新（原文件备份为 .bak-before-phone-bridge）"

# 5) trustedHosts（cordis.patch.yml 末尾追加 connection 段）
$patch = Join-Path $profileDir 'cordis.patch.yml'
$block = @"
# === dsh-phone-bridge: 允许手机通过这个地址访问（install.ps1 添加） ===
- id: connection
  config:
    trustedHosts:
      - __BIND__:57577
      - 127.0.0.1:57577
      - localhost:57577
"@
$block = $block.Replace('__BIND__', $Bind)
if (-not (Select-String -Path $patch -Pattern ([regex]::Escape("$Bind:57577")) -Quiet -ErrorAction SilentlyContinue)) {
  Copy-Item $patch "$patch.bak-before-phone-bridge" -Force
  Add-Content -Path $patch -Value $block -Encoding UTF8
  Write-Host "trustedHosts 已加: ${Bind}:57577"
} else { Write-Host "trustedHosts 里已有 ${Bind}:57577（跳过）" }

# 6) 防火墙
foreach ($port in 57577, 57578) {
  if (-not (Get-NetFirewallRule -DisplayName "DSH phone bridge $port" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName "DSH phone bridge $port" -Direction Inbound -Action Allow -Protocol TCP -LocalPort $port | Out-Null
  }
}
Write-Host "防火墙已放行 57577、57578"
Write-Host ""
Write-Host "完成。现在重启 DSH 桌面版，然后手机上：头像 -> 切换客户端 -> 电脑地址 $Bind:57577（令牌留空）-> 连接"
