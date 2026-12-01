# Windows Integration & `paseo-quick-chat` — Technical Reference

Technical reference for agents and maintainers covering the Windows Explorer right-click menu and the `paseo-quick-chat` Paseo plugin.

## 1. Windows Explorer Right-Click Menu (`install.ps1` / `uninstall.ps1`)

In Paseo 0.18.2, launching `Paseo.exe "<folder>"` directly opens a second Electron window and hits a startup race in `openProjectDirectly` (the pending path is consumed before the daemon WebSocket connects, leaving the window on *"Espace de travail indisponible"*).

To bypass that race and reuse the existing Paseo window:

- **Installed launcher:** `%LOCALAPPDATA%\paseo-context-menu\open-in-paseo.vbs` writes the normalized folder path as UTF-8 JSON (`ADODB.Stream`, preserving accents) to `%LOCALAPPDATA%\paseo-context-menu\open-request.json`, then focuses the existing `Paseo` window (`AppActivate`) or cold-starts `Paseo.exe` without the buggy CLI path arg.
- **Plugin handoff:** `paseo-quick-chat` listens to `window` `focus` and `visibilitychange` (immediate ~50 ms handoff when Paseo is focused) with a 1500 ms fallback poll on `quick_chat.consume_pending` (no-op `existsSync` when idle), deletes `open-request.json`, creates the workspace via `paseo.workspaces.create({ source: { kind: "directory", path } })`, and navigates directly into it once connected.
- **Registry keys (`HKCU`, no admin needed):**
  - `HKCU:\Software\Classes\Directory\shell\OpenInPaseo` (`"%1"`)
  - `HKCU:\Software\Classes\Directory\Background\shell\OpenInPaseo` (`"%V"`)
  - `HKCU:\Software\Classes\DesktopBackground\shell\OpenInPaseo` (`"%V"`)
- **Icon:** `"<Paseo.exe>",0`.
- **Undo:** `uninstall.ps1` removes all three `HKCU` keys and `%LOCALAPPDATA%\paseo-context-menu\`.

## 2. Sidebar Button `"Nouveau chat"` (`plugins/paseo-quick-chat/` + `setup-quick-chat.ps1`)

Built with Paseo's official plugin SDK (`@getpaseo/plugin`, no `app.asar` patches):

- **Install location:** mirrored into `%LOCALAPPDATA%\paseo-enhanced\plugins\paseo-quick-chat\` so the repo checkout can be moved or deleted afterwards.
- **Plugin enablement:** ensures `"pluginsEnabled": true` in `~/.paseo/config.json` (same requirement as `ia-locale`), registers via `paseo plugin add`, and restarts/reloads Paseo's daemon.
- **Server (`index.server.ts`):**
  - Exposes RPC `quick_chat.open` (lowercase regex `/^[a-z][a-z0-9._-]*$/` enforced by Paseo).
  - Resolves the real Windows Desktop path via `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders\Desktop` (handles OneDrive / redirected Desktop folders, falling back to `~/Desktop`).
  - Creates `<Desktop>\Paseo` (`mkdirSync(..., { recursive: true })`) if missing, then calls `paseo.workspaces.create({ source: { kind: "directory", path: dir } })` and returns `{ workspaceId, path }`.
- **Client (`index.client.tsx`):**
  - Contributes `client.addSidebarHeaderItem({ id: "new-chat", title: "Nouveau chat", Component: QuickChatItem })` and a global Command Center entry (`Ctrl+K` → *Nouveau chat*).
  - Inserts `plugin:paseo-quick-chat:new-chat` once into `localStorage["@paseo:app-settings"].sidebarNavItems` immediately after `"new-workspace"` and before `"history"` (preserving any later manual reorder in Paseo Settings → Sidebar).
  - On click, calls `quick_chat.open` and navigates straight to `/h/<hostId>/workspace/<workspaceId>`.
- **Undo:** `setup-quick-chat.ps1 -Remove` removes the plugin from Paseo, restarts the daemon, and deletes `%LOCALAPPDATA%\paseo-enhanced\plugins\paseo-quick-chat\`.

## 3. Startup Optimization (`optimize-paseo.ps1` & Defender exclusions)

### Why Paseo takes 5–11 s on cold start
Audit of Paseo 0.18.2 (`main.log` + `daemon.log`):
- By default, `%APPDATA%\paseo\desktop-settings.json` sets `settings.daemon.keepRunningAfterQuit: false`, so closing Paseo kills its daemon.
- On every reopen, Paseo spawns a fresh worker (`Paseo.exe` 235 MB in Node mode + `app.asar` 126 MB) and serially compiles all 19 built-in plugins via `esbuild.exe` with no disk cache (**~3.0–4.8 s**).
- Note: built-in plugins are hardcoded in `app.asar` and cannot be disabled cleanly via `config.json`; local speech ONNX models (~950 MB) are lazy-loaded on first use and cost <10 ms at startup.

### Safe optimizations implemented
1. **`optimize-paseo.ps1`:**
   - Atomically sets `settings.daemon.keepRunningAfterQuit = true` in `%APPDATA%\paseo\desktop-settings.json` (UTF-8 no BOM, `.bak` backup, requires Paseo closed unless `-Force`). Reopening Paseo skips the entire daemon + 20-plugin compilation step: **UI mount drops to 1.34 s and full connection to 2.07 s** (measured live in `main.log`, down from 4.6–10.9 s).
   - Cleans rotated `daemon.log.1..10` archives if present.
   - Optional `-EnableAutostart`: installs `%LOCALAPPDATA%\paseo-enhanced\start-paseo-daemon.vbs` (`windowStyle = 0`, zero visible window) under `HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\PaseoDaemon` to warm the daemon silently at Windows login.
   - Trade-offs: the daemon stays resident (~300–500 MB RAM) on loopback `127.0.0.1:6767`; Paseo's auto-updater stops it automatically, while manual reinstall requires `paseo daemon stop` first. Revert anytime with `-Undo -All`.
2. **`add-defender-exclusions.ps1` / `remove-defender-exclusions.ps1`:**
   - Narrow exclusions only: `C:\Program Files\Paseo` (signed app binaries + `esbuild.exe`), `%USERPROFILE%\.paseo\daemon.log*`, and `%APPDATA%\paseo\logs`.
   - Deliberately does **not** exclude `~/.paseo` wholesale (agent attachments/data stay scanned), `%APPDATA%\paseo` wholesale, `models/` (not read at startup), or the `Paseo.exe` process.

