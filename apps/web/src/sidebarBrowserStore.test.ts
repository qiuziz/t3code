import { afterEach, describe, expect, it } from "vite-plus/test";

import {
  DEFAULT_SIDEBAR_BROWSER_ID,
  isSidebarBrowserThreadId,
  normalizeSidebarBrowserUrl,
  shouldShowBrowserChrome,
  sidebarBrowserThreadId,
  useSidebarBrowserStore,
} from "./sidebarBrowserStore";

const HTTP_SCHEME = "http";
const HTTPS_SCHEME = "https";

describe("sidebarBrowserStore", () => {
  afterEach(() => {
    useSidebarBrowserStore.getState().resetForTest();
  });

  it("prefixes synthetic thread ids cleanly", () => {
    const id = sidebarBrowserThreadId("workspace");
    expect(isSidebarBrowserThreadId(id)).toBe(true);
    expect(isSidebarBrowserThreadId("regular-thread-id")).toBe(false);
  });

  it("normalizes URLs with http for localhost and https for remote hosts", () => {
    expect(normalizeSidebarBrowserUrl("")).toBeNull();
    expect(normalizeSidebarBrowserUrl("   ")).toBeNull();
    expect(normalizeSidebarBrowserUrl("workbench.local.test")).toBe(
      `${HTTPS_SCHEME}://workbench.local.test`,
    );
    expect(normalizeSidebarBrowserUrl("localhost:3000/app")).toBe(
      `${HTTP_SCHEME}://localhost:3000/app`,
    );
    expect(normalizeSidebarBrowserUrl("127.0.0.1:8080")).toBe(`${HTTP_SCHEME}://127.0.0.1:8080`);
    expect(normalizeSidebarBrowserUrl(`${HTTPS_SCHEME}://docs.local.test/a`)).toBe(
      `${HTTPS_SCHEME}://docs.local.test/a`,
    );
  });

  it("hides browser chrome only on a single loaded tab when not revealed (Option 2)", () => {
    expect(
      shouldShowBrowserChrome({ tabCount: 1, hasLoadedActivePage: true, revealed: false }),
    ).toBe(false);
    expect(
      shouldShowBrowserChrome({ tabCount: 1, hasLoadedActivePage: true, revealed: true }),
    ).toBe(true);
    expect(
      shouldShowBrowserChrome({ tabCount: 1, hasLoadedActivePage: false, revealed: false }),
    ).toBe(true);
    expect(
      shouldShowBrowserChrome({ tabCount: 0, hasLoadedActivePage: false, revealed: false }),
    ).toBe(true);
    expect(
      shouldShowBrowserChrome({ tabCount: 2, hasLoadedActivePage: true, revealed: false }),
    ).toBe(true);
  });

  it("adds, updates, and removes custom items while protecting the built-in Browser item", () => {
    const store = useSidebarBrowserStore.getState();
    expect(store.items).toHaveLength(1);
    expect(store.items[0]?.id).toBe(DEFAULT_SIDEBAR_BROWSER_ID);

    const created = store.addItem({ title: "Workbench", url: "workbench.local.test" });
    expect(created.url).toBe(`${HTTPS_SCHEME}://workbench.local.test`);
    expect(useSidebarBrowserStore.getState().items).toHaveLength(2);

    store.updateItem(created.id, { title: "Workbench v2", url: "localhost:4173" });
    const updated = useSidebarBrowserStore.getState().items.find((i) => i.id === created.id);
    expect(updated?.title).toBe("Workbench v2");
    expect(updated?.url).toBe(`${HTTP_SCHEME}://localhost:4173`);

    store.removeItem(DEFAULT_SIDEBAR_BROWSER_ID);
    store.updateItem(DEFAULT_SIDEBAR_BROWSER_ID, { title: "Hacked" });
    expect(useSidebarBrowserStore.getState().items[0]?.builtIn).toBe(true);

    store.removeItem(created.id);
    expect(useSidebarBrowserStore.getState().items).toHaveLength(1);
  });

  it("toggles, sets, and resets collapsed state", () => {
    const store = useSidebarBrowserStore.getState();
    expect(store.collapsed).toBe(false);

    store.toggleCollapsed();
    expect(useSidebarBrowserStore.getState().collapsed).toBe(true);

    store.setCollapsed(false);
    expect(useSidebarBrowserStore.getState().collapsed).toBe(false);

    store.setCollapsed(true);
    store.resetForTest();
    expect(useSidebarBrowserStore.getState().collapsed).toBe(false);
  });
});
