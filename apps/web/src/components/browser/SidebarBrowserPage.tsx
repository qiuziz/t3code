import { scopeThreadRef } from "@t3tools/client-runtime/environment";
import type { ScopedThreadRef } from "@t3tools/contracts/environment";
import type { PreviewSessionSnapshot } from "@t3tools/contracts/preview";
import { T, useGT } from "gt-react";
import {
  ChevronUpIcon,
  GlobeIcon,
  HomeIcon,
  PencilIcon,
  PinIcon,
  PlusIcon,
  XIcon,
} from "lucide-react";
import { useEffect, useRef, useState } from "react";

import { previewRuntimeTabId } from "~/browser/previewRuntimeTabId";
import { cn } from "~/lib/utils";
import { previewNavStatus, setActivePreviewTab, useThreadPreviewState } from "~/previewStateStore";
import {
  DEFAULT_SIDEBAR_BROWSER_ITEM,
  shouldShowBrowserChrome,
  type SidebarBrowserItem,
  sidebarBrowserThreadId,
  useSidebarBrowserStore,
} from "~/sidebarBrowserStore";
import { usePrimaryEnvironmentId } from "~/state/environments";
import { previewEnvironment } from "~/state/preview";
import { useAtomCommand } from "~/state/use-atom-command";

import { closePreviewSession } from "../preview/closePreviewSession";
import { openPreviewSession } from "../preview/openPreviewSession";
import { previewBridge } from "../preview/previewBridge";
import { FaviconImage } from "../preview/PreviewFaviconIcon";
import { PreviewPanel } from "../preview/PreviewPanel";
import { usePreviewSession } from "../preview/usePreviewSession";
import { Button } from "../ui/button";
import { SharedTooltipTrigger } from "../ui/shared-tooltip";
import { SidebarBrowserItemDialog } from "./SidebarBrowserItemDialog";

function tabDisplayLabel(titleRaw: string | undefined, url: string, fallbackLabel: string): string {
  const title = titleRaw?.trim();
  if (title) return title;
  if (url) {
    try {
      const parsed = new URL(url);
      return parsed.hostname || url;
    } catch {
      return url;
    }
  }
  return fallbackLabel;
}

export function SidebarBrowserPage({ browserId }: { readonly browserId: string }) {
  const items = useSidebarBrowserStore((state) => state.items);
  const primaryEnvironmentId = usePrimaryEnvironmentId();
  const item = items.find((entry) => entry.id === browserId) ?? DEFAULT_SIDEBAR_BROWSER_ITEM;
  if (!primaryEnvironmentId) {
    return (
      <div className="flex min-h-0 flex-1 items-center justify-center bg-background p-8 text-center">
        <p className="text-sm text-muted-foreground">
          <T>Waiting for primary environment…</T>
        </p>
      </div>
    );
  }
  const threadRef = scopeThreadRef(primaryEnvironmentId, sidebarBrowserThreadId(item.id));
  return <SidebarBrowserPageContent key={item.id} item={item} threadRef={threadRef} />;
}

function SidebarBrowserPageContent({
  item,
  threadRef,
}: {
  readonly item: SidebarBrowserItem;
  readonly threadRef: ScopedThreadRef;
}) {
  const gt = useGT();

  const previewState = useThreadPreviewState(threadRef);
  usePreviewSession(threadRef);

  const openPreview = useAtomCommand(previewEnvironment.open);
  const closePreview = useAtomCommand(previewEnvironment.close, "preview close");

  const [hoverRevealed, setHoverRevealed] = useState(false);
  const [manualRevealed, setManualRevealed] = useState(false);
  const [editDialogOpen, setEditDialogOpen] = useState(false);
  const collapseTimerRef = useRef<number | null>(null);
  const autoOpenedUrlRef = useRef<string | null>(null);
  const containerRef = useRef<HTMLDivElement | null>(null);

  const visibleSessions = Object.values(previewState.sessions)
    .filter((session) => !previewState.closingTabIds.has(session.tabId))
    .toSorted((left, right) => (left.tabId < right.tabId ? -1 : left.tabId > right.tabId ? 1 : 0));

  const activeTabId =
    previewState.activeTabId &&
    visibleSessions.some((session) => session.tabId === previewState.activeTabId)
      ? previewState.activeTabId
      : (visibleSessions[0]?.tabId ?? null);

  const activeSnapshot = activeTabId ? (previewState.sessions[activeTabId] ?? null) : null;
  const activeOverlay = activeTabId ? (previewState.desktopByTabId[activeTabId] ?? null) : null;
  const activeNavStatus = previewNavStatus(activeSnapshot, activeOverlay);
  const hasLoadedActivePage = activeSnapshot !== null && activeNavStatus._tag !== "Idle";

  const showChrome = shouldShowBrowserChrome({
    tabCount: visibleSessions.length,
    hasLoadedActivePage,
    revealed: hoverRevealed || manualRevealed,
  });

  const canAutoCollapse = visibleSessions.length === 1 && hasLoadedActivePage;

  const clearCollapseTimer = () => {
    if (collapseTimerRef.current !== null) {
      window.clearTimeout(collapseTimerRef.current);
      collapseTimerRef.current = null;
    }
  };

  const scheduleCollapse = () => {
    clearCollapseTimer();
    if (!canAutoCollapse) return;
    collapseTimerRef.current = window.setTimeout(() => {
      collapseTimerRef.current = null;
      const activeEl = document.activeElement;
      if (activeEl && activeEl.tagName === "INPUT" && containerRef.current?.contains(activeEl)) {
        return;
      }
      setHoverRevealed(false);
      setManualRevealed(false);
    }, 400);
  };

  // oxlint-disable-next-line t3code/no-unreasoned-state-sync -- clears pending hover-collapse timeout on unmount
  useEffect(
    () => () => {
      if (collapseTimerRef.current !== null) {
        window.clearTimeout(collapseTimerRef.current);
        collapseTimerRef.current = null;
      }
    },
    [],
  );

  // oxlint-disable-next-line t3code/no-unreasoned-state-sync -- auto-opens pinned home URL once when entering an empty pinned browser item
  useEffect(() => {
    if (!threadRef || !item.url || !previewState.listLoaded) return;
    if (visibleSessions.length > 0) {
      autoOpenedUrlRef.current = item.url;
      return;
    }
    if (autoOpenedUrlRef.current === item.url) return;
    autoOpenedUrlRef.current = item.url;
    void openPreviewSession({
      openPreview,
      threadRef,
      url: item.url,
    });
  }, [item.url, openPreview, previewState.listLoaded, threadRef, visibleSessions.length]);

  const handleNewTab = () => {
    if (!threadRef) return;
    clearCollapseTimer();
    setManualRevealed(true);
    void openPreviewSession({
      openPreview,
      threadRef,
    });
  };

  const handleCloseTab = (snapshot: PreviewSessionSnapshot) => {
    if (!threadRef) return;
    void closePreviewSession({
      closePreview,
      snapshot,
      tabId: snapshot.tabId,
      threadRef,
    });
  };

  const handleGoHome = () => {
    if (!threadRef || !item.url) return;
    if (activeTabId && previewBridge) {
      const runtimeTabId = previewRuntimeTabId(threadRef, previewState.serverEpoch, activeTabId);
      void previewBridge.navigate(runtimeTabId, item.url);
      return;
    }
    void openPreviewSession({
      openPreview,
      threadRef,
      url: item.url,
    });
  };

  // oxlint-disable-next-line t3code/no-unreasoned-state-sync -- subscribes to Cmd+T/Cmd+L/Cmd+W/Escape browser shortcuts while this page is mounted
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.defaultPrevented) return;
      const mod = event.metaKey || event.ctrlKey;
      const key = event.key.toLowerCase();
      if (mod && !event.shiftKey && !event.altKey && key === "t") {
        event.preventDefault();
        handleNewTab();
        return;
      }
      if (mod && !event.shiftKey && !event.altKey && key === "l") {
        event.preventDefault();
        clearCollapseTimer();
        setManualRevealed(true);
        window.requestAnimationFrame(() => {
          const input = containerRef.current?.querySelector<HTMLInputElement>(
            'input[type="text"], input[type="url"], input:not([type])',
          );
          input?.focus();
          input?.select();
        });
        return;
      }
      if (mod && !event.shiftKey && !event.altKey && key === "w" && activeSnapshot) {
        event.preventDefault();
        handleCloseTab(activeSnapshot);
        return;
      }
      if (key === "escape" && canAutoCollapse && (hoverRevealed || manualRevealed)) {
        clearCollapseTimer();
        setHoverRevealed(false);
        setManualRevealed(false);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  });

  return (
    <div
      ref={containerRef}
      className="relative flex h-full min-h-0 min-w-0 flex-1 flex-col bg-background"
      data-sidebar-browser-page={item.id}
    >
      {/* Top-edge hover sensor above the Electron webview layer (z-30) when chrome is hidden */}
      {!showChrome ? (
        <div
          aria-hidden="true"
          className="absolute inset-x-0 top-0 z-40 h-2 cursor-default"
          onMouseEnter={() => {
            clearCollapseTimer();
            setHoverRevealed(true);
          }}
        />
      ) : null}

      {/* Multi-tab strip shown whenever chrome is visible */}
      {showChrome ? (
        <div
          className="flex h-9 shrink-0 items-center gap-1 border-b border-border bg-background px-2 select-none"
          onMouseEnter={clearCollapseTimer}
          onMouseLeave={scheduleCollapse}
        >
          <div className="flex min-w-0 flex-1 items-center gap-1 overflow-x-auto">
            {visibleSessions.map((session) => {
              const overlay = previewState.desktopByTabId[session.tabId] ?? null;
              const nav = previewNavStatus(session, overlay);
              const tabUrl = nav._tag === "Idle" ? "" : nav.url;
              const isActive = session.tabId === activeTabId;
              const navTitle =
                nav._tag === "Loading" || nav._tag === "Success" ? nav.title : undefined;
              const label = tabDisplayLabel(navTitle, tabUrl, gt`New tab`);
              const faviconSrc = overlay?.favicon?.dataUrl ?? null;

              return (
                <div
                  key={session.tabId}
                  role="tab"
                  aria-selected={isActive}
                  tabIndex={0}
                  onClick={() => setActivePreviewTab(threadRef, session.tabId)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter" || event.key === " ") {
                      event.preventDefault();
                      setActivePreviewTab(threadRef, session.tabId);
                    }
                  }}
                  className={cn(
                    "group flex h-7 max-w-48 min-w-24 cursor-pointer items-center gap-1.5 rounded-md px-2 text-xs transition-colors",
                    isActive
                      ? "bg-accent text-accent-foreground font-medium"
                      : "text-muted-foreground hover:bg-accent/50 hover:text-foreground",
                  )}
                >
                  <FaviconImage
                    sources={[faviconSrc]}
                    fallback={
                      item.url ? (
                        <PinIcon className="size-3.5 shrink-0 opacity-70" />
                      ) : (
                        <GlobeIcon className="size-3.5 shrink-0 opacity-70" />
                      )
                    }
                    className="size-3.5 shrink-0 rounded-xs object-contain"
                  />
                  <span className="min-w-0 flex-1 truncate">{label}</span>
                  <button
                    type="button"
                    aria-label={gt`Close tab`}
                    onClick={(event) => {
                      event.stopPropagation();
                      handleCloseTab(session);
                    }}
                    className="inline-flex size-4 shrink-0 items-center justify-center rounded opacity-60 transition-opacity hover:bg-background/70 hover:opacity-100"
                  >
                    <XIcon className="size-3" />
                  </button>
                </div>
              );
            })}

            <SharedTooltipTrigger
              label={<T>New tab (⌘T)</T>}
              render={
                <Button
                  type="button"
                  size="icon-xs"
                  variant="ghost"
                  aria-label={gt`New tab`}
                  onClick={handleNewTab}
                />
              }
            >
              <PlusIcon className="size-3.5" />
            </SharedTooltipTrigger>
          </div>

          <div className="flex shrink-0 items-center gap-0.5">
            {item.url ? (
              <SharedTooltipTrigger
                label={<T>Go to pinned home</T>}
                render={
                  <Button
                    type="button"
                    size="icon-xs"
                    variant="ghost"
                    aria-label={gt`Go to pinned home`}
                    onClick={handleGoHome}
                  />
                }
              >
                <HomeIcon className="size-3.5" />
              </SharedTooltipTrigger>
            ) : null}

            {!item.builtIn ? (
              <SharedTooltipTrigger
                label={<T>Edit browser item</T>}
                render={
                  <Button
                    type="button"
                    size="icon-xs"
                    variant="ghost"
                    aria-label={gt`Edit browser item`}
                    onClick={() => setEditDialogOpen(true)}
                  />
                }
              >
                <PencilIcon className="size-3.5" />
              </SharedTooltipTrigger>
            ) : null}

            {canAutoCollapse ? (
              <SharedTooltipTrigger
                label={<T>Hide toolbar</T>}
                render={
                  <Button
                    type="button"
                    size="icon-xs"
                    variant="ghost"
                    aria-label={gt`Hide toolbar`}
                    onClick={() => {
                      clearCollapseTimer();
                      setHoverRevealed(false);
                      setManualRevealed(false);
                    }}
                  />
                }
              >
                <ChevronUpIcon className="size-3.5" />
              </SharedTooltipTrigger>
            ) : null}
          </div>
        </div>
      ) : null}

      <div
        className="flex min-h-0 flex-1 flex-col"
        onMouseEnter={() => {
          if (showChrome && canAutoCollapse) {
            scheduleCollapse();
          }
        }}
      >
        <PreviewPanel
          mode="embedded"
          threadRef={threadRef}
          tabId={activeTabId}
          configuredUrls={item.url ? [item.url] : undefined}
          visible
          hideChrome={!showChrome}
        />
      </div>

      {editDialogOpen && !item.builtIn ? (
        <SidebarBrowserItemDialog
          open={editDialogOpen}
          onOpenChange={setEditDialogOpen}
          item={item}
        />
      ) : null}
    </div>
  );
}
