import { ThreadId } from "@t3tools/contracts/baseSchemas";
import * as Schema from "effect/Schema";
import { create } from "zustand";

import { randomUUID } from "./lib/utils";

export interface SidebarBrowserItem {
  readonly id: string;
  readonly title: string;
  /** Optional pinned home URL; null means general multi-tab browser. */
  readonly url: string | null;
  readonly builtIn?: boolean;
}

export const DEFAULT_SIDEBAR_BROWSER_ID = "default";

export const DEFAULT_SIDEBAR_BROWSER_ITEM: SidebarBrowserItem = Object.freeze({
  id: DEFAULT_SIDEBAR_BROWSER_ID,
  title: "",
  url: null,
  builtIn: true,
});

const SIDEBAR_BROWSER_THREAD_PREFIX = "__sidebar_browser__:";

const STORAGE_KEY = "t3code:sidebar-browser-items:v1";
const COLLAPSED_STORAGE_KEY = "t3code:sidebar-browser-collapsed:v1";

const decodeThreadId = Schema.decodeUnknownSync(ThreadId);

export function sidebarBrowserThreadId(browserId: string): ThreadId {
  return decodeThreadId(`${SIDEBAR_BROWSER_THREAD_PREFIX}${browserId}`);
}

export function isSidebarBrowserThreadId(threadId: string): boolean {
  return threadId.startsWith(SIDEBAR_BROWSER_THREAD_PREFIX);
}

export function normalizeSidebarBrowserUrl(raw: string): string | null {
  const trimmed = raw.trim();
  if (!trimmed) return null;
  if (/^(?:[a-zA-Z][a-zA-Z\d+.-]*:\/\/|about:)/i.test(trimmed)) {
    return trimmed;
  }
  const isLocal =
    /^(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\])(?::\d+)?(?:\/|$)/i.test(trimmed) ||
    /^\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?(?:\/|$)/.test(trimmed);
  return `${isLocal ? "http" : "https"}://${trimmed}`;
}

export function shouldShowBrowserChrome(input: {
  readonly tabCount: number;
  readonly hasLoadedActivePage: boolean;
  readonly revealed: boolean;
}): boolean {
  if (input.revealed) return true;
  if (input.tabCount !== 1) return true;
  return !input.hasLoadedActivePage;
}

function readStoredPinnedItems(): SidebarBrowserItem[] {
  if (typeof window === "undefined") return [];
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return [];
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    const items: SidebarBrowserItem[] = [];
    const seen = new Set<string>([DEFAULT_SIDEBAR_BROWSER_ID]);
    for (const entry of parsed) {
      if (typeof entry !== "object" || entry === null) continue;
      const record = entry as Record<string, unknown>;
      const id = typeof record.id === "string" ? record.id.trim() : "";
      const title = typeof record.title === "string" ? record.title.trim() : "";
      const url = typeof record.url === "string" ? normalizeSidebarBrowserUrl(record.url) : null;
      if (!id || !title || seen.has(id)) continue;
      seen.add(id);
      items.push({ id, title, url });
    }
    return items;
  } catch {
    return [];
  }
}

function writeStoredPinnedItems(items: readonly SidebarBrowserItem[]): void {
  if (typeof window === "undefined") return;
  try {
    const pinned = items
      .filter((item) => !item.builtIn && item.id !== DEFAULT_SIDEBAR_BROWSER_ID)
      .map(({ id, title, url }) => ({ id, title, url }));
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(pinned));
  } catch {
    // Ignore storage quota or private-mode errors.
  }
}

function readStoredCollapsed(): boolean {
  if (typeof window === "undefined") return false;
  try {
    return window.localStorage.getItem(COLLAPSED_STORAGE_KEY) === "1";
  } catch {
    return false;
  }
}

function writeStoredCollapsed(collapsed: boolean): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(COLLAPSED_STORAGE_KEY, collapsed ? "1" : "0");
  } catch {
    // Ignore storage quota or private-mode errors.
  }
}

function initialItems(): SidebarBrowserItem[] {
  return [DEFAULT_SIDEBAR_BROWSER_ITEM, ...readStoredPinnedItems()];
}

interface SidebarBrowserStoreState {
  items: SidebarBrowserItem[];
  collapsed: boolean;
  setCollapsed: (collapsed: boolean) => void;
  toggleCollapsed: () => void;
  addItem: (input: { readonly title: string; readonly url: string | null }) => SidebarBrowserItem;
  updateItem: (
    id: string,
    patch: { readonly title?: string; readonly url?: string | null },
  ) => void;
  removeItem: (id: string) => void;
  resetForTest: () => void;
}

export const useSidebarBrowserStore = create<SidebarBrowserStoreState>((set) => ({
  items: initialItems(),
  collapsed: readStoredCollapsed(),
  setCollapsed: (collapsed) => {
    writeStoredCollapsed(collapsed);
    set({ collapsed });
  },
  toggleCollapsed: () => {
    set((state) => {
      const next = !state.collapsed;
      writeStoredCollapsed(next);
      return { collapsed: next };
    });
  },
  addItem: ({ title, url }) => {
    const item: SidebarBrowserItem = {
      id: randomUUID(),
      title: title.trim(),
      url: url ? normalizeSidebarBrowserUrl(url) : null,
    };
    set((state) => {
      const next = [...state.items, item];
      writeStoredPinnedItems(next);
      return { items: next };
    });
    return item;
  },
  updateItem: (id, patch) => {
    if (id === DEFAULT_SIDEBAR_BROWSER_ID) return;
    set((state) => {
      const next = state.items.map((item) => {
        if (item.id !== id || item.builtIn) return item;
        const nextTitle = patch.title !== undefined ? patch.title.trim() || item.title : item.title;
        const nextUrl =
          patch.url !== undefined
            ? patch.url
              ? normalizeSidebarBrowserUrl(patch.url)
              : null
            : item.url;
        return { ...item, title: nextTitle, url: nextUrl };
      });
      writeStoredPinnedItems(next);
      return { items: next };
    });
  },
  removeItem: (id) => {
    if (id === DEFAULT_SIDEBAR_BROWSER_ID) return;
    set((state) => {
      const next = state.items.filter((item) => item.id !== id || item.builtIn);
      writeStoredPinnedItems(next);
      return { items: next };
    });
  },
  resetForTest: () => {
    const next = [DEFAULT_SIDEBAR_BROWSER_ITEM];
    writeStoredPinnedItems(next);
    writeStoredCollapsed(false);
    set({ items: next, collapsed: false });
  },
}));
