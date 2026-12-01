import type { PluginServerContext } from "@getpaseo/plugin/server";
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { consumePendingOpenRpc, openQuickChatRpc } from "./shared/rpc";

const PENDING_MAX_AGE_MS = 90_000;

function pendingRequestPath(): string {
  const localAppData = process.env.LOCALAPPDATA ?? join(homedir(), "AppData", "Local");
  return join(localAppData, "paseo-context-menu", "open-request.json");
}

/**
 * Resolves the user's real Windows Desktop folder (handles OneDrive / redirected
 * Desktop paths via User Shell Folders, falling back to ~/Desktop).
 */
function resolveDesktopDir(): string {
  const home = homedir();
  if (process.platform === "win32") {
    try {
      const out = execFileSync(
        "reg",
        [
          "query",
          "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\User Shell Folders",
          "/v",
          "Desktop",
        ],
        { encoding: "utf8", timeout: 3000, windowsHide: true },
      );
      const match = out.match(/Desktop\s+REG_(?:EXPAND_)?SZ\s+(.+)/i);
      if (match?.[1]) {
        const expanded = match[1]
          .trim()
          .replace(/%([^%]+)%/g, (_m, name: string) => process.env[name] ?? `%${name}%`);
        if (expanded && existsSync(expanded)) {
          return expanded;
        }
      }
    } catch {
      // Fallback below
    }
  }
  return join(home, "Desktop");
}

function ensureQuickChatDir(): string {
  const dir = join(resolveDesktopDir(), "Paseo");
  mkdirSync(dir, { recursive: true });
  return dir;
}

function takePendingFolderPath(): string | null {
  const file = pendingRequestPath();
  if (!existsSync(file)) return null;
  try {
    const raw = readFileSync(file, "utf8").replace(/^\uFEFF/, "").trim();
    const st = statSync(file);
    rmSync(file, { force: true });
    if (!raw) return null;
    const ageMs = Date.now() - st.mtimeMs;
    if (ageMs > PENDING_MAX_AGE_MS) return null;
    const parsed = JSON.parse(raw) as { path?: unknown };
    if (typeof parsed.path !== "string") return null;
    const target = parsed.path.trim();
    if (!target || !existsSync(target) || !statSync(target).isDirectory()) return null;
    return target;
  } catch {
    try {
      rmSync(file, { force: true });
    } catch {
      // Ignore cleanup error
    }
    return null;
  }
}

export default function contribute(server: PluginServerContext) {
  let openingPending = false;

  server.handle(openQuickChatRpc, async (_input, { paseo }) => {
    const dir = ensureQuickChatDir();
    const workspace = await paseo.workspaces.create({
      source: { kind: "directory", path: dir },
    });
    return {
      workspaceId: workspace.id,
      path: dir,
    };
  });

  server.handle(consumePendingOpenRpc, async (_input, { paseo }) => {
    if (openingPending) return { pending: null };
    const targetDir = takePendingFolderPath();
    if (!targetDir) return { pending: null };
    openingPending = true;
    try {
      const workspace = await paseo.workspaces.create({
        source: { kind: "directory", path: targetDir },
      });
      return {
        pending: {
          workspaceId: workspace.id,
          path: targetDir,
        },
      };
    } finally {
      openingPending = false;
    }
  });

  return () => {};
}
