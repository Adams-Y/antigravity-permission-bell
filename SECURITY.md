# Security Policy / 安全策略

[中文](#中文) | [English](#english)

---

## 中文

### 安全与隐私承诺

`antigravity-permission-bell` 仅作为本地权限等待提醒器运行，代码库遵守以下硬性边界：

- **零联网**：不发起任何 HTTP/HTTPS 请求，不连接远程服务器，不打开或监听任何网络端口。
- **零 UI 自动化 / 零键鼠模拟**：不使用 UI Automation、不读取屏幕或窗口控件树、不模拟鼠标点击或键盘输入；`PreToolUse` 固定返回 `{"decision":"allow"}` 以保留 Antigravity 原生审批框。
- **零敏感信息落盘**：`toolCall.args`、`lastUserInput`、文件内容及原始工作区路径均不写入磁盘。`state\` 与 `logs\health.txt` 仅保存不可逆 SHA-256 摘要、时间戳与错误码。
- **严格音频白名单**：仅允许 `%SystemRoot%\Media\` 或插件 `sounds\` 目录内的本地 `.wav` 文件，拒绝 UNC 路径、URL、重解析点（符号链接/联接点），并校验 `RIFF` / `WAVE` 文件头。

### 威胁模型与 NTFS 只读锁边界

- 本插件通过 `scripts\acl_lock.ps1 -Action Lock` 提供可选的目录/文件只读锁定，主要用于**防止常规进程或 Agent 意外改写插件脚本与 `hooks.json`**。
- 为确保普通用户无需管理员提权即可自行解锁，默认锁定会保留当前用户的 `WRITE_DAC` 权限。因此它**不是**针对高权限进程或本地管理员的绝对安全边界。
- 钩子命令中的 `-ExecutionPolicy Bypass` 仅作用于该次临时 PowerShell 子进程，不会修改系统级或当前用户的全局 PowerShell 执行策略。

### 漏洞报告

如发现安全隐患或路径校验绕过问题：
- 请使用本仓库 GitHub 页面 **Security → Advisories** 的 **Private vulnerability reporting** 功能私下提交；
- **严禁在公开 Issue 中粘贴完整日志、本机用户名、绝对路径、对话 ID 或命令参数**（如需排障，仅附带 `logs\health.txt` 中的错误码即可）。

---

## English

### Security & Privacy Commitments

`antigravity-permission-bell` operates strictly as a local sound-notification helper with the following boundaries:

- **Zero Network Activity**: No HTTP/HTTPS calls, no telemetry, and no open or listening sockets.
- **Zero UI Automation / Input Simulation**: Does not read screen contents or window control trees, and never simulates clicks or keystrokes. `PreToolUse` always returns `{"decision":"allow"}` to preserve Antigravity's native permission dialog.
- **No Sensitive Data Persisted**: `toolCall.args`, `lastUserInput`, file contents, and raw workspace paths are never written to disk. `state\` and `logs\health.txt` store only truncated SHA-256 hashes, timestamps, and error codes.
- **Strict WAV Allowlist**: Only local `.wav` files under `%SystemRoot%\Media\` or the plugin's `sounds\` directory with valid `RIFF`/`WAVE` headers and no reparse points are permitted.

### Threat Model & NTFS Lock Boundary

- `scripts\acl_lock.ps1 -Action Lock` is an optional hardening measure designed to **prevent accidental modification of plugin scripts and `hooks.json` by normal processes or agents**.
- Because `WRITE_DAC` is preserved so standard users can unlock without UAC elevation, it is **not** an absolute security boundary against elevated or administrator processes.
- `-ExecutionPolicy Bypass` in hook commands applies strictly to that single child PowerShell process and never modifies system-wide execution policies.

### Reporting a Vulnerability

- Please report security issues privately via **GitHub Security Advisories (Private vulnerability reporting)** on this repository.
- **Never paste full logs, Windows usernames, local paths, conversation IDs, or command arguments in public issues.** Share only error codes from `logs\health.txt` when troubleshooting.
