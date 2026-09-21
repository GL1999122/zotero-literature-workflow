# Zotero 论文双语翻译组件安装指南

Codex Bilingual Reader + PDFMathTranslate-next + BabelDOC 便携引擎（Windows 实战版）

本指南总结了一套在 Windows 上完整搭建 **Zotero 论文双语 PDF 翻译** 环境的流程，并收录了实际部署中踩过的 4 个典型坑及修复方法。按顺序执行即可在新电脑上复现。

## 组件架构

| 组件 | 作用 | 本指南验证版本 |
|---|---|---|
| Zotero | 文献管理与 PDF 阅读 | 9.0.6（7+ 均适用） |
| Codex Bilingual Reader 插件 | 翻译入口、API 配置、双语附件挂载 | 1.4.5 |
| PDFMathTranslate-next + BabelDOC 便携引擎 | PDF 解析、排版、双语合成 | 2.9.0 / 0.6.4 |
| Node.js | 启动器运行时（`node.exe` 需在 PATH） | 24.x |
| OpenAI 兼容 API | 翻译模型服务 | DeepSeek（`deepseek-chat`） |

整套引擎为便携包（自带 Python 3.13 embeddable 运行时），**目标机器无需安装 Python**。

## 前置要求

- Windows 10/11
- 已注册 DeepSeek（或其他 OpenAI 兼容服务）并取得 API Key
- 约 3 GB 磁盘空间（便携引擎）

## 标准安装流程

### 1. 安装 Node.js

从 https://nodejs.org 安装 LTS 版本。安装后在 PowerShell 执行 `node --version` 确认可用。

### 2. 安装 Zotero

从 https://www.zotero.org 下载安装，完成后运行一次并配置好数据目录。

### 3. 安装 Codex Bilingual Reader 插件

从插件提供方获取 `.xpi` 安装包（本指南基于 v1.4.5），然后：

Zotero 菜单 → 工具（Tools） → 插件（Plugins） → 齿轮图标 → Install Plugin From File… → 选择 `.xpi` → 重启 Zotero。

### 4. 初始化 PDF 翻译引擎

打开 Zotero 设置 → Codex Bilingual Reader 配置页，按插件引导下载/配置便携翻译引擎。引擎会安装在 Zotero profile 目录下的 `codex-bilingual-runtime\` 文件夹，结构如下：

```
codex-bilingual-runtime\
├── scripts\
│   ├── translate-preserved-pdf-cli.mjs    # 启动器
│   ├── codex-cli-translator.py            # 翻译桥
│   └── codex-batch-broker.py              # 批量调度
└── .tools\
    └── pdf2zh-next-staging-<版本>\
        └── pdf2zh\
            ├── pdf2zh.exe                 # 引擎主程序
            ├── runtime\                   # 便携 Python 3.13
            └── site-packages\             # babeldoc / sklearn 等
```

> **强烈建议**：若你的 Windows 用户名或 profile 路径较长，请先阅读下方「问题 2：长路径」一节，把 `codex-bilingual-runtime` 安装/移动到类似 `C:\cbr` 的短路径再继续，可一次性避开整类问题。

### 5. 配置翻译 API

在插件配置页按以下参数设置（以 DeepSeek 为例）：

| 配置项 | 值 |
|---|---|
| 后端（backend） | API（OpenAI 兼容） |
| API Base URL | `https://api.deepseek.com` |
| API Key | 你的 `sk-...` 密钥 |
| 模型 | `deepseek-chat` |

### 6. 测试连接

点击配置页的「测试连接」按钮，应返回成功。若报错，按下方「已知问题」逐条排查。

### 7. 翻译验证

在文献条目上发起翻译，先用 **第一页** 试翻，确认以下三点后再翻全文：

1. 双语 PDF 已作为子附件挂载到条目；
2. 排版符合预期（英文原文与中文译文分开显示、互不遮挡）；
3. 公式、图片、表格保留完整。

---

## 已知问题与修复（实战记录）

以下 4 个问题均在 Windows 实机部署中真实出现，附定位过程与修复步骤。

### 问题 1：测试连接报 `PathUtils.join: NS_ERROR_FILE_UNRECOGNIZED_PATH`

**现象**：点击「测试连接」直接抛 `NS_ERROR_FILE_UNRECOGNIZED_PATH (0x80520001)`。

**根因**：插件在未手动配置 Node 路径时会扫描 `PATH` 环境变量寻找 `node.exe`。若 PATH 中混入了 Unix 风格条目（常见于安装过 Git Bash / MSYS2 的机器，如 `/bin`），`PathUtils.join("/bin", "node.exe")` 会因首参数不是 Windows 绝对路径而抛错。

**定位方法**：在 PowerShell 执行以下命令，出现 `0x80520001` 的条目即为元凶：

```powershell
$env:PATH -split ';' | ForEach-Object { $p = $_; try { $js = @"
const pu = { join: (a, b) => { if (!/^[A-Za-z]:[\\/]/.test(a) && !a.startsWith('\\\\')) throw new Error('0x80520001'); return a + '\\' + b; } };
try { pu.join(process.argv[1], 'node.exe') } catch (e) { console.log('THROWS:', process.argv[1]) }
"@; node -e $js $p } catch {} }
```

**修复**（二选一）：

- **治本**：从 PATH 中移除 Unix 风格条目（检查「系统属性 → 环境变量」）；
- **打补丁**：解包插件 XPI（复制为 `.zip` 后解压），编辑 `content/scripts/main.js` 中 `nodeExecutablePath()` 的 PATH 过滤，改为只保留 Windows 绝对路径：

```javascript
// 修改前
const pathEntries = String(Services.env.get("PATH") || "").split(";").filter(Boolean);
// 修改后
const pathEntries = String(Services.env.get("PATH") || "")
  .split(";")
  .filter((entry) => /^[A-Za-z]:[\\/]/.test(entry) || entry.startsWith("\\\\"));
```

改完重新打包为 zip、改回 `.xpi` 扩展名，替换原插件文件并重启 Zotero。

### 问题 2：翻译报 `ModuleNotFoundError: No module named 'sklearn...._radius_neighbors_classmode'`

**现象**：测试连接通过，但正式翻译时引擎报 sklearn 模块缺失。

**根因**：**Windows MAX_PATH 260 字符限制**。引擎装在 `%APPDATA%\Zotero\...\Profiles\<xxx>.default\` 深目录下时，`site-packages` 内某些 `.pyd` 文件完整路径超过 260 字符。文件实际存在，但 Python 导入时 `stat` 失败（WinError 3），被误判为模块不存在。

**验证方法**（PowerShell）：

```powershell
$f = Get-ChildItem '<引擎site-packages路径>\sklearn' -Recurse -Filter '*.pyd' | Select-Object -First 1
$f.FullName.Length   # 大于 260 即中招
Test-Path $f.FullName  # 返回 False 说明路径超限
```

**修复**：把整个 `codex-bilingual-runtime` 移动到短路径（如 `C:\cbr`），并同步更新配置。**注意**：必须物理移动，junction 链接无效——Node.js 的 ES 模块入口会把 junction 解析回长真实路径。

```powershell
# 1. 退出 Zotero，确认无残留进程
Get-Process zotero -ErrorAction SilentlyContinue | Stop-Process -Force

# 2. 物理移动（同盘移动为瞬间 rename）
$src = "$env:APPDATA\Zotero\Zotero\Profiles\<xxx>.default\codex-bilingual-runtime"
Move-Item $src 'C:\cbr'

# 3. 原位置留 junction 兼容旧引用
cmd /c mklink /J $src 'C:\cbr'

# 4. 更新 prefs.js 中两处路径（<xxx>.default\prefs.js）
#    extensions.zotero.codex-bilingual-reader.preservedPdfEnginePath   -> C:\\cbr\\.tools\\...\\pdf2zh.exe
#    extensions.zotero.codex-bilingual-reader.preservedPdfLauncherPath -> C:\\cbr\\scripts\\translate-preserved-pdf-cli.mjs
```

### 问题 3：翻译极慢 / 日志出现 `WinError 10061 由于目标计算机积极拒绝`

**现象**：测试连接正常，但翻译每个批次都要重试多轮，速度慢数倍；进度文件（`codex-fragment-progress.jsonl`）中出现大量：

```
"error": "OpenAI-compatible API request failed: <urlopen error [WinError 10061] 由于目标计算机积极拒绝，无法连接。>"
```

**根因**：启动器 `translate-preserved-pdf-cli.mjs` 在未显式设置代理环境变量时，**硬编码注入默认代理 `http://127.0.0.1:7897`**。本机没有运行该端口代理时，所有 API 请求先失败一轮再走降级逐片段重试。

**修复**：编辑 `<引擎>\scripts\translate-preserved-pdf-cli.mjs`，将：

```javascript
HTTP_PROXY: process.env.HTTP_PROXY || "http://127.0.0.1:7897",
HTTPS_PROXY: process.env.HTTPS_PROXY || "http://127.0.0.1:7897",
ALL_PROXY: process.env.ALL_PROXY || "http://127.0.0.1:7897",
```

改为（仅显式配置时才传代理）：

```javascript
...(process.env.HTTP_PROXY ? { HTTP_PROXY: process.env.HTTP_PROXY } : {}),
...(process.env.HTTPS_PROXY ? { HTTPS_PROXY: process.env.HTTPS_PROXY } : {}),
...(process.env.ALL_PROXY ? { ALL_PROXY: process.env.ALL_PROXY } : {}),
```

仓库附带 `tools/patch-launcher-proxy.ps1` 可自动完成此修改。修改后无需重启 Zotero（每次翻译都会新起进程）。

**验证**：修复后重翻，进度文件中 `batch_completed` 事件应为 `fallback=0`，单批次 30 片段约 7 秒完成。

### 问题 4：双语 PDF 在 Zotero 中文字重叠遮挡

**现象**：翻译成功、双语 PDF 已挂载，但在 Zotero 阅读器中英文与中文叠在一起无法阅读。用 Adobe Reader / Chrome 打开同一文件却显示正常。

**根因**：引擎生成的左右拼接双语页（单页宽度翻倍）内部内容流结构较复杂，Zotero 内置的 PDF.js 渲染器兼容性不足导致文字错位叠加。PDF 数据本身完好（文本层左右分区正确、无重叠）。

**修复**：用仓库附带的 `tools/build-side-by-side.py` 将 **原文 PDF + 译文 PDF（mono）** 以整页 XObject 方式重建左右分栏版（左英文、右中文），结构极简（每页仅两个页面引用），任何渲染器均可正确显示：

```bash
python tools/build-side-by-side.py 原文.pdf 译文mono.pdf 双语输出.pdf
```

生成后替换 Zotero storage 中挂载的双语附件文件（原文件建议先备份为 `.bak`），关闭再重新打开该附件即可。

---

## 附带脚本

| 脚本 | 用途 | 依赖 |
|---|---|---|
| `tools/build-side-by-side.py` | 将原文与译文合成为左英右中的分栏双语 PDF | pymupdf |
| `tools/patch-launcher-proxy.ps1` | 一键移除启动器硬编码的代理默认值 | PowerShell 5+ |

`build-side-by-side.py` 也可直接用翻译引擎自带的便携 Python 运行：

```powershell
& 'C:\cbr\.tools\<引擎版本目录>\pdf2zh\runtime\python.exe' tools\build-side-by-side.py ...
```

## 关键配置参考（prefs.js）

配置前缀：`extensions.zotero.codex-bilingual-reader.`

| 键 | 含义 | 示例值 |
|---|---|---|
| `backend` | 翻译后端 | `api` |
| `apiBaseURL` | API 地址 | `https://api.deepseek.com` |
| `apiKey` | API 密钥 | `sk-...` |
| `apiModel` | 模型名 | `deepseek-chat` |
| `preservedPdfEnginePath` | 引擎主程序绝对路径 | `C:\cbr\.tools\...\pdf2zh.exe` |
| `preservedPdfLauncherPath` | 启动器绝对路径 | `C:\cbr\scripts\translate-preserved-pdf-cli.mjs` |

> 路径类配置务必使用**完整绝对路径**，且总长度尽量控制在 260 字符以内（见问题 2）。

## 排障通用思路

1. 翻译任务的运行日志与进度都在输出目录：`<storage>\codex-bilingual-pdf\<task-id>\`，重点看 `codex-fragment-progress.jsonl`（批次/片段级事件）与 `codex-fatal-error.json`（致命错误）；
2. 「测试连接」只做环境检查不调用 API，网络类问题只会在正式翻译时暴露；
3. 修改引擎脚本后无需重装，重发起翻译即生效；修改插件 XPI 后需重启 Zotero。

---

*本指南基于 Zotero 9.0.6 / 插件 1.4.5 / 引擎 2.9.0 (BabelDOC 0.6.4) / Node 24 / DeepSeek API 于 Windows 实机验证。*
