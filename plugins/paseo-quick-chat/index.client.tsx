import type { PluginClientContext, PluginSidebarItemProps } from "@getpaseo/plugin/client";
import { useRpc } from "@getpaseo/plugin/client";
import { useToast } from "@getpaseo/plugin/client/react-native";
import { SidebarRow } from "@getpaseo/plugin/client/ui";
import { useCallback, useEffect, useRef, useState } from "react";
import { consumePendingOpenRpc, openQuickChatRpc } from "./shared/rpc";

const ITEM_ID = "new-chat";
const ITEM_KEY = `plugin:paseo-quick-chat:${ITEM_ID}`;
const APP_SETTINGS_STORAGE = "@paseo:app-settings";
const BUILTIN_HEADER_ORDER = ["new-workspace", "history", "search", "schedules"] as const;
const CONTEXT_MENU_POLL_MS = 1500;

interface KeyValueStore {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
}

/**
 * Places "Nouveau chat" once right between "Nouvel espace de travail" and "Historique"
 * in Paseo's sidebar settings; respects any later manual reordering by the user.
 */
function placeQuickChatInSidebar(): void {
  try {
    const storage = (globalThis as { localStorage?: KeyValueStore }).localStorage;
    if (!storage) return;
    const raw = storage.getItem(APP_SETTINGS_STORAGE);
    const settings = raw ? (JSON.parse(raw) as Record<string, unknown>) : {};
    const existing = Array.isArray(settings.sidebarNavItems)
      ? (settings.sidebarNavItems as Array<{ key?: unknown; visible?: unknown }>)
      : [];

    if (existing.some((entry) => entry?.key === ITEM_KEY)) return;

    const next: Array<{ key: string; visible: boolean }> = [];
    const seen = new Set<string>();

    if (existing.length > 0) {
      let inserted = false;
      for (const entry of existing) {
        if (typeof entry?.key !== "string" || seen.has(entry.key)) continue;
        seen.add(entry.key);
        next.push({ key: entry.key, visible: entry.visible !== false });
        if (entry.key === "new-workspace" && !inserted) {
          seen.add(ITEM_KEY);
          next.push({ key: ITEM_KEY, visible: true });
          inserted = true;
        }
      }
      if (!inserted) {
        const histIdx = next.findIndex((entry) => entry.key === "history");
        const item = { key: ITEM_KEY, visible: true };
        if (histIdx >= 0) next.splice(histIdx, 0, item);
        else next.unshift(item);
      }
    } else {
      for (const id of BUILTIN_HEADER_ORDER) {
        next.push({ key: id, visible: true });
        if (id === "new-workspace") {
          next.push({ key: ITEM_KEY, visible: true });
        }
      }
    }

    storage.setItem(APP_SETTINGS_STORAGE, JSON.stringify({ ...settings, sidebarNavItems: next }));
  } catch {
    // Leave Paseo's sidebar order alone if storage shape changes.
  }
}

function navigateToWorkspaceRoute(hostId: string, workspaceId: string): void {
  const route = `/h/${encodeURIComponent(hostId)}/workspace/${encodeURIComponent(workspaceId)}`;
  const win = globalThis as {
    history?: { pushState(data: unknown, unused: string, url?: string | URL | null): void };
    dispatchEvent?: (ev: Event) => boolean;
    PopStateEvent?: new (type: string) => Event;
    location?: { assign(url: string): void };
  };
  if (win.history && typeof win.dispatchEvent === "function" && typeof win.PopStateEvent === "function") {
    win.history.pushState(null, "", route);
    win.dispatchEvent(new win.PopStateEvent("popstate"));
    return;
  }
  win.location?.assign(route);
}

function QuickChatItem({ host }: PluginSidebarItemProps) {
  const openQuickChat = useRpc(openQuickChatRpc);
  const consumePendingOpen = useRpc(consumePendingOpenRpc);
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const pollingRef = useRef(false);

  // Listen for Windows Explorer "Ouvrir dans Paseo" requests without triggering Paseo's second-instance race
  useEffect(() => {
    let active = true;
    const check = async () => {
      if (!active || pollingRef.current) return;
      pollingRef.current = true;
      try {
        const res = await consumePendingOpen({});
        if (active && res?.pending?.workspaceId) {
          navigateToWorkspaceRoute(host.id, res.pending.workspaceId);
        }
      } catch {
        // Ignore transient poll errors while daemon reconnects
      } finally {
        pollingRef.current = false;
      }
    };
    void check();
    const timer = setInterval(() => {
      void check();
    }, CONTEXT_MENU_POLL_MS);
    const onFocus = () => {
      void check();
    };
    const onVisibility = () => {
      if (typeof document !== "undefined" && document.visibilityState === "visible") {
        void check();
      }
    };
    const win = globalThis as {
      addEventListener?: (type: string, listener: () => void) => void;
      removeEventListener?: (type: string, listener: () => void) => void;
    };
    win.addEventListener?.("focus", onFocus);
    if (typeof document !== "undefined") {
      document.addEventListener("visibilitychange", onVisibility);
    }
    return () => {
      active = false;
      clearInterval(timer);
      win.removeEventListener?.("focus", onFocus);
      if (typeof document !== "undefined") {
        document.removeEventListener("visibilitychange", onVisibility);
      }
    };
  }, [consumePendingOpen, host.id]);

  const handlePress = useCallback(async () => {
    if (busy) return;
    setBusy(true);
    try {
      const { workspaceId } = await openQuickChat({});
      navigateToWorkspaceRoute(host.id, workspaceId);
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      toast.error(`Impossible d'ouvrir un Nouveau chat : ${msg}`);
    } finally {
      setBusy(false);
    }
  }, [busy, host.id, openQuickChat, toast]);

  return (
    <SidebarRow
      icon="MessageCircle"
      active={false}
      onPress={() => {
        void handlePress();
      }}
    />
  );
}

export default function contribute(client: PluginClientContext) {
  placeQuickChatInSidebar();
  const cleanups = [
    client.addSidebarHeaderItem({
      id: ITEM_ID,
      title: "Nouveau chat",
      Component: QuickChatItem,
    }),
    client.addCommandCenterItem({
      id: "open-quick-chat",
      title: "Nouveau chat (Bureau\\Paseo)",
      icon: "MessageCircle",
      keywords: ["chat", "nouveau", "scratch", "paseo", "rapide"],
      context: "global",
      onSelect: async ({ rpc }) => {
        const { workspaceId } = await rpc(openQuickChatRpc, {});
        const hosts = (client as unknown as { hosts?: { getSnapshot(): Array<{ serverId: string; status: string }> } }).hosts?.getSnapshot() ?? [];
        const hostId = hosts.find((h) => h.status === "online")?.serverId ?? hosts[0]?.serverId;
        if (hostId) navigateToWorkspaceRoute(hostId, workspaceId);
      },
    }),
  ];
  return () => cleanups.forEach((cleanup) => cleanup());
}
