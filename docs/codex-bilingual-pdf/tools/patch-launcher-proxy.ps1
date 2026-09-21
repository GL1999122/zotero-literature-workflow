# patch-launcher-proxy.ps1 — 移除翻译启动器硬编码的默认代理 127.0.0.1:7897
#
# 背景: translate-preserved-pdf-cli.mjs 在未显式设置代理环境变量时会
#       强制注入 http://127.0.0.1:7897。本机无此代理时, 所有 API 请求
#       先失败(WinError 10061)再逐片段降级重试, 翻译速度慢数倍。
#
# 用法:
#   .\patch-launcher-proxy.ps1 -LauncherPath "C:\cbr\scripts\translate-preserved-pdf-cli.mjs"
#
# 脚本行为: 自动备份原文件为 .bak-<时间戳>, 修改后用 node --check 校验
#           语法(若 node 不可用则跳过校验并提示)。

param(
    [Parameter(Mandatory = $true)]
    [string]$LauncherPath
)

if (-not (Test-Path $LauncherPath)) {
    Write-Error "File not found: $LauncherPath"
    exit 1
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = "$LauncherPath.bak-$timestamp"
Copy-Item $LauncherPath $backup -Force
Write-Host "Backup created: $backup"

$content = Get-Content $LauncherPath -Raw -Encoding UTF8
$original = $content

$replacements = @(
    @{
        Old = '  HTTP_PROXY: process.env.HTTP_PROXY || "http://127.0.0.1:7897",'
        New = '  ...(process.env.HTTP_PROXY ? { HTTP_PROXY: process.env.HTTP_PROXY } : {}),'
    },
    @{
        Old = '  HTTPS_PROXY: process.env.HTTPS_PROXY || "http://127.0.0.1:7897",'
        New = '  ...(process.env.HTTPS_PROXY ? { HTTPS_PROXY: process.env.HTTPS_PROXY } : {}),'
    },
    @{
        Old = '  ALL_PROXY: process.env.ALL_PROXY || "http://127.0.0.1:7897",'
        New = '  ...(process.env.ALL_PROXY ? { ALL_PROXY: process.env.ALL_PROXY } : {}),'
    }
)

$patched = 0
foreach ($r in $replacements) {
    if ($content.Contains($r.Old)) {
        $content = $content.Replace($r.Old, $r.New)
        $patched++
    }
}

if ($patched -eq 0) {
    if ($content.Contains('127.0.0.1:7897')) {
        Write-Warning "Found 7897 references but patterns did not match exactly; manual review required."
    } else {
        Write-Host "Already patched (no hardcoded proxy defaults found). Nothing to do."
    }
    Remove-Item $backup -ErrorAction SilentlyContinue
    exit 0
}

Set-Content -Path $LauncherPath -Value $content -Encoding UTF8 -NoNewline
Write-Host "Patched $patched of 3 proxy lines in $LauncherPath"

$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
    node --check $LauncherPath
    if ($LASTEXITCODE -eq 0) { Write-Host "Syntax check: OK" }
    else {
        Write-Warning "Syntax check FAILED - restoring backup."
        Copy-Item $backup $LauncherPath -Force
        exit 1
    }
} else {
    Write-Host "node not found on PATH; skipped syntax check."
}
Write-Host "Done. Re-run the translation to verify (no restart needed)."
