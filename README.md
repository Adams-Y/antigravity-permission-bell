# Antigravity Permission Bell

[中文说明](#中文说明) | [English](#english)

> **非官方声明 / Unofficial Notice**：`antigravity-permission-bell` 是社区维护的第三方辅助插件，与 Google 或 Antigravity 官方无任何隶属、赞助或背书关系。GitHub 仓库仅为开源代码托管，不代表已上架 Antigravity 官方插件市场。

---

## 中文说明

一个用于 **Windows 版 Antigravity** 的轻量级全局权限提示音插件。当 `run_command`、`write_file`、`edit_file`、`read_file` 等工具调用等待用户审批超过设定阈值时，在本地播放 Windows 提示音并按间隔补响，避免后台切换窗口时错过审批弹窗。

### 它做什么 / 不做什么

- **做什么**：通过 `PreToolUse` / `PostToolUse` / `Stop` 钩子记录待处理工具调用的时间差，在后台运行轻量 PowerShell Watcher，超时后播放本地 `.wav` 提示音。
- **不做什么**：
  - **不自动点击**“允许”或“拒绝”，**不修改**任何 Antigravity 权限白名单或自动放行规则；
  - `PreToolUse` 固定返回 `{"decision":"allow"}`（Antigravity 保留原生审批框的契约返回值），既不自动放行，也不误拦截；
  - 不读取屏幕或 UI 控件树（零 UIA），不模拟任何鼠标或键盘输入，不联网。

### 已测试环境与兼容性

- **已验证环境**（2026-12）：
  - **操作系统**：Windows 10 家庭版（10.0.19045 / Build 19045）
  - **PowerShell**：Windows PowerShell 5.1（5.1.19041.4648）
- **未验证环境**：Windows 11、PowerShell 7+，以及未来 Antigravity 客户端版本若修改钩子输入字段（如 `cwd`、`fullyIdle`）或 `matcher` 语法，可能影响插件行为——**未实测的组合均视为未验证**。

### 核心特性

- **每对话单 Watcher + 拒绝/取消即停响**：允许后由 `PostToolUse` 清理状态；点击“拒绝”或中断时触发 `Stop`，立即清理该对话挂起状态并停止响铃。
- **本地音频峰值放大**：附带 [scripts/boost_uac_sound.ps1](scripts/boost_uac_sound.ps1)（纯 PowerShell 16-bit PCM 处理，无需 ffmpeg/Python），可将系统自带的 `Windows User Account Control.wav` 本地无失真放大为更清晰的提示音。
- **按工作区区分 Profile**：内置 `strict` / `balanced` / `relaxed` 三档延迟与补响策略，支持按路径前缀匹配不同项目。
- **中文环境兼容与可选只读锁**：3 个钩子入口统一强制 UTF-8 读取 `stdin`（修复 PowerShell 5.1 默认 GBK 导致的中文解析异常）；提供 `acl_lock.ps1` 支持 SHA-256 基线校验与可选 NTFS 只读锁定。

### 快速安装

> 建议先阅读仓库中的 [install.ps1](install.ps1) 与 `scripts\*.ps1` 再运行，不推荐使用 `irm ... | iex` 等远程一键执行方式。

1. 克隆仓库或下载 Release 压缩包，在仓库根目录打开 PowerShell 运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

安装脚本会自动完成以下操作（不会修改系统级执行策略，也不触碰其他插件的配置或钩子）：
1. 部署插件到 `%USERPROFILE%\.gemini\config\plugins\permission-bell\`；
2. 本地放大系统 UAC 音效生成 `sounds\uac_loud.wav`（若系统缺失该文件，自动回退为 Windows 内置提示音）；
3. 若目标目录尚无 `config.json`，则由 `config.example.json` 生成默认配置（已存在则保留原配置）；
4. 初始化 `manifest\manifest.sha256` 校验基线；
5. 运行 `scripts\test_sound.ps1` 进行配置与音频试听自检。

> **重要提示**：Antigravity 会在对话初始化时缓存 `hooks.json`，**安装或修改 `hooks.json` 后需新开对话生效**。

关于 `-ExecutionPolicy Bypass`：钩子命令与安装命令中使用 `-ExecutionPolicy Bypass` 仅作用于该次临时 PowerShell 子进程，不会修改系统或用户的全局 PowerShell 执行策略。

常用安装参数：
- `-SkipBoost`：跳过本地放大 UAC 音效，直接使用 Windows 内置音效；
- `-ForceConfig`：强制用默认模板覆盖现有 `config.json`；
- `-Lock`：安装完成后对代码区执行 NTFS 只读锁定（仅用于防常规进程误改，保留当前用户 `WRITE_DAC` 解锁权限，并非针对管理员的绝对安全边界）。

### 配置与 Profile 说明

安装目录中的 `config.json`（完整模板见 [config.example.json](config.example.json)）可随时修改，无需重启插件：

- `defaultProfile`：默认档位，可选 `strict`（首响 1500ms）、`balanced`（首响 2000ms）、`relaxed`（首响 4500ms）。
- `repeatIntervalMs` / `maxRepeats`：补响间隔（默认 `60000` ms）与最大补响次数（默认 `5` 次，设为 `-1` 可无限补响直至处理）。
- `workspaceProfiles`：按工作区路径前缀匹配档位（最长前缀优先），例如：
  ```json
  "workspaceProfiles": {
    "C:\\Projects\\critical-repo": "strict",
    "D:\\Workspaces\\sandbox": "relaxed"
  }
  ```
- `watchedTools`：监听的工具列表，默认 `["run_command", "write_file", "edit_file", "read_file"]`。如需新增其他工具（如 MCP 工具），需同步更新 `config.json` 的 `watchedTools` 与 `hooks.json` 的 `matcher`（修改 `hooks.json` 后需更新哈希并新开对话）。
- `stopSoundEnabled` / `stopSoundPath`：是否在整轮对话完全结束时播放提示音（默认 `false`）。
- 容错行为：`config.json` 缺失或 JSON 损坏时，自动回退到内置默认值并在 `logs\health.txt` 记录错误码，绝不阻断 Antigravity 工具执行。

### 数据、隐私与安全边界

- **读取的字段**：仅读取钩子 `stdin` 中的 `conversationId`、`toolCall.id`、`toolCall.name`、`cwd`、`workspacePaths`、`fullyIdle`、`continuationActive`。
- **绝不读取或落盘的字段**：彻底丢弃 `toolCall.args`、`lastUserInput`、文件内容及原始工作区路径。
- **本地写入内容**：`state\<convHash>\` 仅存短 SHA-256 摘要、时间戳与本地锁（用完即删）；`logs\health.txt` 仅记录时间与错误码（256KB 自动轮转）。
- **联网与进程**：零联网、零端口监听、不开机自启；后台 Watcher 仅在存在待处理工具调用时短暂存活，宿主机退出或状态清空后自动退出。
- **音频路径白名单**：仅允许 `%SystemRoot%\Media\` 或插件 `sounds\` 目录内的本地 `.wav` 文件，拦截 UNC 路径、URL 与重解析点，并校验 `RIFF` + `WAVE` 文件头。

更多细节请参阅 [SECURITY.md](SECURITY.md)。

### 已知限制与常见问题（FAQ）

1. **为什么自动放行的慢命令也会响铃？**
   本插件基于“Hook 超时推断”而非“UI 弹窗事件”。在 `PreToolUse` 阶段无法预知单次调用是否会被自动放行，因此**已自动放行但耗时超过 `delayMs` 的慢命令仍会响铃**。此外，终端命令内部的交互输入（如 `Proceed? (y/N)`）不经过监听工具，也不会触发本插件。
2. **安装后没响怎么排查？**
   运行下方 `test_sound.ps1` 检查配置、哈希与音频链路，并查看 `logs\health.txt` 错误码；同时确认已在安装后**新开了 Antigravity 对话**。
3. **杀毒软件 / EDR 对隐藏 PowerShell 进程误报怎么办？**
   由于插件通过 `Start-Process -WindowStyle Hidden` 与 `-ExecutionPolicy Bypass` 拉起本地 Watcher，部分安全软件可能产生启发式告警。所有脚本均未做混淆或编码隐藏，您可以先通读 `scripts\*.ps1` 确认无误后再按需放行。

### 常用运维命令

```powershell
$pluginDir = Join-Path $env:USERPROFILE '.gemini\config\plugins\permission-bell'

# 自检配置、哈希完整性、试听提示音并查看 health.txt
powershell -NoProfile -ExecutionPolicy Bypass -File "$pluginDir\scripts\test_sound.ps1"

# 若启用了只读锁定，修改 hooks.json 或脚本前先解锁 -> 修改 -> 更新哈希 -> 重锁
powershell -NoProfile -ExecutionPolicy Bypass -File "$pluginDir\scripts\acl_lock.ps1" -Action Unlock
powershell -NoProfile -ExecutionPolicy Bypass -File "$pluginDir\scripts\acl_lock.ps1" -Action UpdateHash
powershell -NoProfile -ExecutionPolicy Bypass -File "$pluginDir\scripts\acl_lock.ps1" -Action Lock
```

### 卸载方式

关闭 Antigravity 后运行（脚本会先停止本插件残留的 Watcher 进程、解除只读锁，再仅删除本插件目录，不会触碰其他插件或 Antigravity 主配置）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\permission-bell\scripts\uninstall.ps1"
```

---

## English

A lightweight global sound-notification plugin for **Antigravity on Windows**. When tool calls (`run_command`, `write_file`, `edit_file`, `read_file`) wait for user approval longer than a configured threshold, it plays a local Windows WAV alert and repeats at intervals so you never miss a permission prompt.

### What It Does / Does NOT Do

- **Does**: Tracks pending tool-call durations via `PreToolUse`, `PostToolUse`, and `Stop` hooks and plays local `.wav` alerts from a lightweight background PowerShell watcher.
- **Does NOT**:
  - **Never** auto-clicks "Allow" or "Deny", and **never** alters Antigravity permission rules or allowlists;
  - `PreToolUse` always returns `{"decision":"allow"}` so Antigravity's native permission dialog is preserved;
  - **Zero** UI Automation (UIA), **zero** mouse/keyboard simulation, and **zero** network access.

### Tested Environment & Compatibility

- **Verified (2026-12)**: Windows 10 Home (10.0.19045 / Build 19045) with Windows PowerShell 5.1 (5.1.19041.4648).
- **Unverified**: Windows 11, PowerShell 7+, and future Antigravity versions if hook payloads (`cwd`, `fullyIdle`, etc.) or `matcher` syntax change.

### Quick Start

> Inspect [install.ps1](install.ps1) and `scripts\*.ps1` before running. Avoid `irm ... | iex` remote one-liners.

Clone the repository or download a release archive, then run in PowerShell from the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

(`-ExecutionPolicy Bypass` applies only to that single PowerShell process and never changes your system-wide execution policy.)

The installer deploys files to `%USERPROFILE%\.gemini\config\plugins\permission-bell\`, locally boosts Windows' built-in UAC WAV into `sounds\uac_loud.wav` (falling back to built-in Windows sounds if absent), creates a default `config.json` only if missing, initializes `manifest\manifest.sha256`, and runs `scripts\test_sound.ps1`.

> **Important**: Antigravity caches `hooks.json` when a conversation starts. **Open a new Antigravity conversation after installing or editing `hooks.json`.**

Optional flags: `-SkipBoost`, `-ForceConfig`, `-Lock`.

### Data, Privacy & Security

- **Read**: Only `conversationId`, `toolCall.id`, `toolCall.name`, `cwd`, `workspacePaths`, `fullyIdle`, and `continuationActive` from hook `stdin`.
- **Never Read or Persisted**: `toolCall.args`, `lastUserInput`, file contents, and raw workspace paths are discarded.
- **Written Locally**: `state\` stores truncated SHA-256 hashes, timestamps, and lock files (cleaned up on completion/reject/stop); `logs\health.txt` records timestamps and error codes only.
- **WAV Allowlist**: Only local `.wav` files under `%SystemRoot%\Media\` or `sounds\` with valid `RIFF`/`WAVE` headers and no reparse points are allowed.
- See [SECURITY.md](SECURITY.md) for threat model, NTFS lock boundaries, and vulnerability reporting.

### Known Limitations & FAQ

1. **Timeout-Inference Caveat**: Because `PreToolUse` cannot know in advance whether a call will be auto-approved, a slow auto-approved tool call running longer than `delayMs` will still trigger an alert. Interactive prompts inside a running shell command (e.g. `Proceed? (y/N)`) are not covered.
2. **Troubleshooting No Sound**: Run `scripts\test_sound.ps1`, check `logs\health.txt`, and verify you started a **new** Antigravity conversation.
3. **Antivirus False Positives**: Hidden PowerShell watchers launched with `-ExecutionPolicy Bypass` may trigger heuristic alerts in some AV/EDR tools. All scripts are plain, unobfuscated PowerShell for full inspection.

### Uninstall

Close Antigravity and run (stops any active plugin watcher processes, unlocks ACLs, and removes only this plugin directory):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\plugins\permission-bell\scripts\uninstall.ps1"
```

### License, Changelog & Notice

- Code: [MIT License](LICENSE) | Changes: [CHANGELOG.md](CHANGELOG.md) | Security: [SECURITY.md](SECURITY.md)
- Windows system audio files (such as `Windows User Account Control.wav`) remain the copyright of Microsoft Corporation and are **not** distributed in this repository; `boost_uac_sound.ps1` processes the user's own local Windows file at install time.
