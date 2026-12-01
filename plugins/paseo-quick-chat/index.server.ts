import type { PluginServerContext } from "@getpaseo/plugin/server";
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { openQuickChatRpc } from "./shared/rpc";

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

export default function contribute(server: PluginServerContext) {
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

  return () => {};
}
