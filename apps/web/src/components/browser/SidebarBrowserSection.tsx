import { scopeThreadRef } from "@t3tools/client-runtime/environment";
import { useLocation, useNavigate } from "@tanstack/react-router";
import { T, useGT } from "gt-react";
import {
  ChevronDownIcon,
  GlobeIcon,
  PencilIcon,
  PinIcon,
  PlusIcon,
  Trash2Icon,
} from "lucide-react";
import { memo, useState } from "react";

import { cn } from "~/lib/utils";
import { useThreadPreviewState } from "~/previewStateStore";
import {
  DEFAULT_SIDEBAR_BROWSER_ID,
  type SidebarBrowserItem,
  sidebarBrowserThreadId,
  useSidebarBrowserStore,
} from "~/sidebarBrowserStore";
import { usePrimaryEnvironmentId } from "~/state/environments";
import { previewEnvironment } from "~/state/preview";
import { useAtomCommand } from "~/state/use-atom-command";

import { closePreviewSession } from "../preview/closePreviewSession";
import { FaviconImage } from "../preview/PreviewFaviconIcon";
import { SharedTooltipTrigger } from "../ui/shared-tooltip";
import { useSidebarMobile } from "../ui/sidebar";
import { SidebarBrowserItemDialog } from "./SidebarBrowserItemDialog";

const SidebarBrowserRow = memo(function SidebarBrowserRow({
  item,
  isActive,
  onSelect,
  onEdit,
  onRemove,
}: {
  readonly item: SidebarBrowserItem;
  readonly isActive: boolean;
  readonly onSelect: (id: string) => void;
  readonly onEdit: (item: SidebarBrowserItem) => void;
  readonly onRemove: (item: SidebarBrowserItem) => void;
}) {
  const gt = useGT();
  const primaryEnvironmentId = usePrimaryEnvironmentId();
  const threadRef = primaryEnvironmentId
    ? scopeThreadRef(primaryEnvironmentId, sidebarBrowserThreadId(item.id))
    : null;
  const previewState = useThreadPreviewState(threadRef);
  const closePreview = useAtomCommand(previewEnvironment.close, "preview close");

  const visibleSessions = Object.values(previewState.sessions).filter(
    (session) => !previewState.closingTabIds.has(session.tabId),
  );
  const tabCount = visibleSessions.length;
  const activeTabId = previewState.activeTabId ?? visibleSessions[0]?.tabId ?? null;
  const activeOverlay = activeTabId ? (previewState.desktopByTabId[activeTabId] ?? null) : null;
  const faviconSrc = activeOverlay?.favicon?.dataUrl ?? null;

  const showBadge = item.builtIn ? tabCount > 0 : tabCount > 1;

  const handleRemove = () => {
    if (threadRef && visibleSessions.length > 0) {
      for (const session of visibleSessions) {
        void closePreviewSession({
          closePreview,
          snapshot: session,
          tabId: session.tabId,
          threadRef,
        });
      }
    }
    onRemove(item);
  };

  return (
    <div
      role="button"
      tabIndex={0}
      onClick={() => onSelect(item.id)}
      onKeyDown={(event) => {
        if (event.key === "Enter" || event.key === " ") {
          event.preventDefault();
          onSelect(item.id);
        }
      }}
      className={cn(
        "group relative flex h-7 cursor-pointer items-center gap-2 rounded-md px-2 text-xs transition-colors select-none",
        isActive
          ? "bg-sidebar-row-active text-sidebar-foreground font-medium"
          : "text-sidebar-muted-foreground hover:bg-sidebar-row-hover hover:text-sidebar-foreground",
      )}
      data-sidebar-browser-item={item.id}
    >
      <FaviconImage
        sources={[faviconSrc]}
        fallback={
          item.builtIn ? (
            <GlobeIcon className="size-3.5 shrink-0 opacity-75" />
          ) : (
            <PinIcon className="size-3.5 shrink-0 opacity-75" />
          )
        }
        className="size-3.5 shrink-0 rounded-xs object-contain"
      />
      <span className="min-w-0 flex-1 truncate">{item.builtIn ? gt`Browser` : item.title}</span>

      {showBadge ? (
        <span className="inline-flex h-4 min-w-4 shrink-0 items-center justify-center rounded-full bg-sidebar-border/80 px-1 text-3xs font-medium text-sidebar-muted-foreground group-hover:hidden">
          {tabCount}
        </span>
      ) : null}

      {!item.builtIn ? (
        <div className="hidden shrink-0 items-center gap-0.5 group-hover:flex">
          <SharedTooltipTrigger
            label={<T>Edit</T>}
            render={
              <button
                type="button"
                aria-label={gt`Edit browser item`}
                onClick={(event) => {
                  event.stopPropagation();
                  onEdit(item);
                }}
                className="inline-flex size-5 items-center justify-center rounded text-sidebar-muted-foreground hover:bg-sidebar-border/70 hover:text-sidebar-foreground"
              />
            }
          >
            <PencilIcon className="size-3" />
          </SharedTooltipTrigger>
          <SharedTooltipTrigger
            label={<T>Remove</T>}
            render={
              <button
                type="button"
                aria-label={gt`Remove browser item`}
                onClick={(event) => {
                  event.stopPropagation();
                  handleRemove();
                }}
                className="inline-flex size-5 items-center justify-center rounded text-sidebar-muted-foreground hover:bg-sidebar-border/70 hover:text-destructive"
              />
            }
          >
            <Trash2Icon className="size-3" />
          </SharedTooltipTrigger>
        </div>
      ) : null}
    </div>
  );
});

export function SidebarBrowserSection() {
  const gt = useGT();
  const navigate = useNavigate();
  const { isMobile, setOpenMobile } = useSidebarMobile();
  const pathname = useLocation({ select: (location) => location.pathname });
  const items = useSidebarBrowserStore((state) => state.items);
  const collapsed = useSidebarBrowserStore((state) => state.collapsed);
  const setCollapsed = useSidebarBrowserStore((state) => state.setCollapsed);
  const toggleCollapsed = useSidebarBrowserStore((state) => state.toggleCollapsed);
  const removeItem = useSidebarBrowserStore((state) => state.removeItem);

  const [dialogOpen, setDialogOpen] = useState(false);
  const [editingItem, setEditingItem] = useState<SidebarBrowserItem | null>(null);

  const navigateToBrowser = (browserId: string) => {
    if (isMobile) setOpenMobile(false);
    void navigate({
      to: "/browser/$browserId",
      params: { browserId },
    });
  };

  const handleRemove = (item: SidebarBrowserItem) => {
    removeItem(item.id);
    if (pathname === `/browser/${item.id}`) {
      void navigate({
        to: "/browser/$browserId",
        params: { browserId: DEFAULT_SIDEBAR_BROWSER_ID },
      });
    }
  };

  return (
    <div
      className={cn("mb-2 border-b border-sidebar-border/60 px-1", collapsed ? "pb-1" : "pb-2")}
      data-sidebar-browser-section
    >
      <div className={cn("flex items-center justify-between px-1.5", !collapsed && "mb-1")}>
        <button
          type="button"
          aria-expanded={!collapsed}
          onClick={toggleCollapsed}
          className="inline-flex min-w-0 flex-1 cursor-pointer items-center gap-1 rounded py-0.5 text-left text-3xs font-semibold tracking-wider text-sidebar-muted-foreground/75 uppercase transition-colors hover:text-sidebar-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring/70"
        >
          <ChevronDownIcon
            aria-hidden
            className={cn("size-3 shrink-0 transition-transform", collapsed && "-rotate-90")}
          />
          <span className="truncate">
            <T>Browser</T>
          </span>
        </button>
        <SharedTooltipTrigger
          label={<T>Add pinned page</T>}
          render={
            <button
              type="button"
              aria-label={gt`Add pinned page`}
              onClick={() => {
                setEditingItem(null);
                setDialogOpen(true);
              }}
              className="inline-flex size-5 cursor-pointer items-center justify-center rounded text-sidebar-muted-foreground transition-colors hover:bg-sidebar-row-hover hover:text-sidebar-foreground"
            />
          }
        >
          <PlusIcon className="size-3" />
        </SharedTooltipTrigger>
      </div>

      {!collapsed ? (
        <div className="flex flex-col gap-0.5">
          {items.map((item) => (
            <SidebarBrowserRow
              key={item.id}
              item={item}
              isActive={pathname === `/browser/${item.id}`}
              onSelect={navigateToBrowser}
              onEdit={(target) => {
                setEditingItem(target);
                setDialogOpen(true);
              }}
              onRemove={handleRemove}
            />
          ))}
        </div>
      ) : null}

      {dialogOpen ? (
        <SidebarBrowserItemDialog
          key={editingItem?.id ?? "new"}
          open={dialogOpen}
          onOpenChange={setDialogOpen}
          item={editingItem}
          onSaved={(saved) => {
            if (!editingItem) {
              setCollapsed(false);
              navigateToBrowser(saved.id);
            }
          }}
        />
      ) : null}
    </div>
  );
}
