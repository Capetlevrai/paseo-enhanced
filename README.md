# Paseo Enhanced (Windows)

Lean, low-token **Oh My Pi (`omp`)** setup and Windows workflow improvements for **Paseo** (`getpaseo/paseo`), fully isolated from the [`ia-locale`](https://github.com/Capetlevrai/ia-locale) plugin.

## Benchmarks (Live Paseo 0.18.2 + Refuseless DeepSeek V4.1 Flash)

| Metric | Before (stock `omp`) | After (lean default) | Delta |
| --- | ---: | ---: | ---: |
| **Turn 1 input tokens** | 9,592 | **6,548** | **-32%** |
| **Total input** (identical web search) | 32,959 | **15,833** | **-52%** |
| **Real API cost** (Refuseless rates) | $0.00200 | **$0.00119** | **-41%** |

## Quick Start

```powershell
# Configure Oh My Pi in Paseo with the lean profile by default
# (keeps files, terminal, free web search/fetch, and Paseo's own tools;
# cuts heavy IDE/browser/telemetry overhead and hot-reloads Paseo)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1
```

- **Want every stock Oh My Pi tool back?** Add `-Full`.
- **Disable the Oh My Pi provider cleanly:** add `-Remove`.
- **Safe with `ia-locale` (`capet-local`):** only touches `agents.providers.omp` in `~/.paseo/config.json` and `%LOCALAPPDATA%\paseo-enhanced\oh-my-pi\eco.yml`. Never touches `%LOCALAPPDATA%\CapetLocal\` or `~/.omp/agent/config.yml`.

## Files

- [`setup-oh-my-pi.ps1`](setup-oh-my-pi.ps1) — Enables Oh My Pi in Paseo with the lean profile by default (`-Full`, `-Tools`, `-SkipInstall`, `-Remove`)
- [`oh-my-pi/eco.yml`](oh-my-pi/eco.yml) — Managed lean Oh My Pi config (`defaultThinkingLevel: low`, keyless web search/fetch, no LSP/debug/browser/telemetry)
- [`docs/OH-MY-PI.md`](docs/OH-MY-PI.md) — Technical reference for agents & advanced users (benchmarks, config internals, `ia-locale` isolation, troubleshooting)
