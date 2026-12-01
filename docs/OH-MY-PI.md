# Oh My Pi (`omp`) in Paseo — Technical Reference

Field notes and verified configuration for running **Oh My Pi** cleanly and cheaply in **Paseo 0.18.2** (Windows 11).

Tested versions: Paseo 0.18.2, `omp` 19.1.1 (standalone), Refuseless (`refuseless/deepseek-v4.1-flash-abliterated-fast`).

## How Paseo launches Oh My Pi

Unlike T3 Code, Paseo speaks native Oh My Pi RPC v2 directly (no shim required) and reads `agents.providers.omp` from `~/.paseo/config.json` (or `$PASEO_HOME/config.json`):

```json
"agents": {
  "providers": {
    "omp": {
      "enabled": true,
      "command": [
        "omp",
        "--no-lsp",
        "--tools",
        "read,bash,edit,write,grep,glob,web_search,ask",
        "--config",
        "C:/Users/<you>/AppData/Local/paseo-enhanced/oh-my-pi/eco.yml"
      ]
    }
  }
}
```

Paseo applies `command` via `{ mode: "replace", argv: provider.command }` and reloads `config.json` live with `paseo reload`. Both `omp --version` and `omp update` continue to work cleanly with these flags.

## What the lean profile keeps vs. trims

- **Kept `omp` tools (8):** `read`, `bash`, `edit` (hashline), `write`, `grep`, `glob`, `web_search` (+ keyless `fetch`), `ask`.
- **Kept Paseo integration:** Paseo's own host tools (`OmpHostToolRouter`), `paseo-handoff`, voice/dictation, and UI modes (`Full Access`, `Write Approval`, `Always Ask`) remain untouched.
- **Trimmed via `eco.yml` & `--tools`:** `lsp`, `debug`, `ast_edit`, `eval`/browser, `find`, `todo`, `wait`, `task` (in-process subagents), `providers.cacheWarming`, `telemetry.otlpExportEnabled`, `dev.autoqa`; `defaultThinkingLevel` set to `low`.

## Live Benchmark (`refuseless/deepseek-v4.1-flash-abliterated-fast`)

Identical web search prompt executed live through Paseo's daemon (`paseo run --provider omp --thinking low`):

| Metric | Before (stock `omp`) | After (lean default) | Delta |
| --- | ---: | ---: | ---: |
| Turn 1 input tokens | 9,592 | **6,548** | **-31.7%** |
| Total input tokens | 32,959 (3 turns) | **15,833** (2 turns) | **-52.0%** |
| Output tokens | 356 | 357 | ~0% |
| Real cost ($0.12 in / $0.025 cache / $0.45 out) | $0.00200 | **$0.00119** | **-40.7%** |
| `web_search` + `read` accuracy | OK | **OK** | No regression |

## Isolation with `ia-locale` (`capet-local`)

The [`ia-locale`](https://github.com/Capetlevrai/ia-locale) plugin uses its own provider ID (`capet-local`) and its own OMP directory (`%LOCALAPPDATA%\CapetLocal\omp\`).

`setup-oh-my-pi.ps1` only writes:
- `%LOCALAPPDATA%\paseo-enhanced\oh-my-pi\eco.yml`
- `agents.providers.omp` inside `~/.paseo/config.json` (atomic write, UTF-8 no BOM, `.bak` backup)

It never modifies `capet-local`, `~/.omp/agent/config.yml`, or `%LOCALAPPDATA%\CapetLocal\`.

## Customizing, rolling back, or removing

```powershell
# Custom tool list (e.g. web research only)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1 -SkipInstall -Tools "web_search,read,write,ask"

# Restore stock Oh My Pi (all 16 tools)
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1 -SkipInstall -Full

# Disable agents.providers.omp and clear managed command
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-oh-my-pi.ps1 -Remove
```

If you already configured a custom `command` on `agents.providers.omp`, the script preserves it and prints a warning instead of overwriting it.

## Adding Refuseless / DeepSeek V4.1 to Oh My Pi

Paseo's `omp` provider reads custom providers from `~/.omp/agent/models.yml` (shared with standalone `omp` and T3 Code; keep API keys out of git repos):

```yaml
providers:
  refuseless:
    baseUrl: https://api.refuseless.com/v1
    apiKey: <your-refuseless-api-key>
    api: openai-completions
    compat:
      supportsStore: false
      supportsDeveloperRole: false
      reasoningContentField: reasoning_content
      maxTokensField: max_tokens
    models:
      - id: deepseek-v4.1-flash-abliterated-fast
        name: DeepSeek V4.1 Flash Abliterated Fast
        reasoning: true
        thinking:
          mode: effort
          efforts: [low, high, max]
          defaultLevel: low
        input: [text, image]
        cost: { input: 0.12, output: 0.45, cacheRead: 0.025, cacheWrite: 0 }
        contextWindow: 1048576
        maxTokens: 65536
```

## Troubleshooting

| Symptom | Cause & Fix |
| --- | --- |
| *"Timed out waiting for OMP to become ready"* (after 20 s) | Check that the **selected Paseo workspace folder still exists on disk**. In Paseo 0.18.2, a deleted `cwd` triggers `ENOENT` on `spawn("omp")` which `JsonlRpcProcess` turns into a 20 s ready timeout. Switch to an existing workspace (or archive/delete the dead one) and click Retry. |
| Models do not appear after editing `models.yml` | Verify `omp models ls <pattern>` works in a terminal, then click Refresh / Retry in Paseo. |
| `omp` is too old | Paseo requires `omp >= 16.3.9` (19.x recommended). Update with `omp update` (standalone) or `bun install -g @oh-my-pi/pi-coding-agent` (Bun). |
