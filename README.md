# Paseo Enhanced (Windows)

Lean, low-token **Oh My Pi (`omp`)** setup, Windows Explorer right-click menu (**Ouvrir dans Paseo**), and a **Nouveau chat** quick-launch sidebar button for **Paseo** (`getpaseo/paseo`) — fully isolated from [`ia-locale`](https://github.com/Capetlevrai/ia-locale).

## Benchmarks (Live Paseo 0.18.2 + Refuseless DeepSeek V4.1 Flash)

| Metric | Before (stock `omp`) | After (lean default) | Delta |
| --- | ---: | ---: | ---: |
| **Turn 1 input tokens** | 9,592 | **6,548** | **-32%** |
| **Total input** (identical web search) | 32,959 | **15,833** | **-52%** |
| **Real API cost** (Refuseless rates) | $0.00200 | **$0.00119** | **-41%** |

## Quick Start

```powershell
# 1. Lean Oh My Pi profile in Paseo (default: -32% Turn-1 tokens, -41% cost; add -Full for stock tools)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1

# 2. Windows Explorer right-click menu ("Ouvrir dans Paseo" on folders, folder background & Desktop — no admin)
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

# 3. Sidebar button "Nouveau chat" (between "Nouvel espace de travail" & "Historique", opens Desktop\Paseo)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-quick-chat.ps1
```

- **Safe with `ia-locale` (`capet-local`):** never touches `%LOCALAPPDATA%\CapetLocal\`, `capet-local`, or `~/.omp/agent/config.yml`.
- **Windows 11 right-click menu:** appears under *Afficher plus d'options* (`Shift + Right-click`).
- **Uninstall / revert:**
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
  powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-quick-chat.ps1 -Remove
  powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1 -Full
  ```

## Files

- [`setup-oh-my-pi.ps1`](setup-oh-my-pi.ps1) + [`oh-my-pi/eco.yml`](oh-my-pi/eco.yml) — Lean Oh My Pi profile in Paseo (`-Full`, `-Tools`, `-SkipInstall`, `-Remove`)
- [`install.ps1`](install.ps1) / [`uninstall.ps1`](uninstall.ps1) + [`open-in-paseo.vbs`](open-in-paseo.vbs) — Windows Explorer right-click menu (`HKCU`)
- [`setup-quick-chat.ps1`](setup-quick-chat.ps1) + [`plugins/paseo-quick-chat/`](plugins/paseo-quick-chat/) — Native Paseo sidebar plugin **Nouveau chat** (`Desktop\Paseo`)
- [`docs/OH-MY-PI.md`](docs/OH-MY-PI.md) & [`docs/WINDOWS.md`](docs/WINDOWS.md) — Detailed technical docs for agents & advanced users
