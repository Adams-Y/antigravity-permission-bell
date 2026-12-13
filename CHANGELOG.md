# Changelog

All notable changes to this project will be documented in this file.

## [1.0.0] - 2026-12-14

### Added
- Initial open-source release of `antigravity-permission-bell` for Antigravity on Windows.
- Pure-hook (`PreToolUse`, `PostToolUse`, `Stop`) per-conversation single-watcher architecture (`scripts/watch_conversation.ps1`).
- Non-intrusive `PreToolUse` contract returning `{"decision":"allow"}` to preserve native Antigravity permission prompts.
- Immediate pending-state cleanup on `Stop` when a user rejects or cancels a tool call.
- Workspace profile matching (`strict`, `balanced`, `relaxed`) via `config.json` / `config.example.json`.
- Pure PowerShell 16-bit PCM WAV peak normalizer (`scripts/boost_uac_sound.ps1`) for local amplification of Windows' built-in UAC sound.
- One-click installer (`install.ps1`), self-check (`scripts/test_sound.ps1`), SHA-256 integrity + NTFS ACL lock (`scripts/acl_lock.ps1`), and clean uninstaller (`scripts/uninstall.ps1`).
- Bilingual documentation (`README.md`, `SECURITY.md`) and MIT `LICENSE`.

### Verified Environment
- Windows 10 Home (10.0.19045 / Build 19045) with Windows PowerShell 5.1 (5.1.19041.4648).
- Other Windows versions (e.g., Windows 11), PowerShell 7+, and future Antigravity hook contract changes are unverified.
