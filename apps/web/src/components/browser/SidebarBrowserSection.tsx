import { scopeThreadRef } from "@t3tools/client-runtime/environment";
import { useLocation, useNavigate } from "@tanstack/react-router";
import { T, useGT } from "gt-react";
import { GlobeIcon, PencilIcon, PinIcon, PlusIcon, Trash2Icon } from "lucide-react";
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
import { Popover, PopoverPopup, PopoverTrigger } from "../ui/popover";
import { SharedTooltipTrigger } from "../ui/shared-tooltip";
import { SidebarMenuButton, SidebarMenuItem, useSidebarMobile } from "../ui/sidebar";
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
        "group/browser-row relative flex h-8 cursor-pointer items-center gap-2 rounded-md px-2 text-xs transition-colors select-none",
        isActive
          ? "bg-accent text-accent-foreground font-medium"
          : "text-popover-foreground/85 hover:bg-accent/60 hover:text-accent-foreground",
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
        <span
          className={cn(
            "inline-flex h-4 min-w-4 shrink-0 items-center justify-center rounded-full bg-muted px-1 text-3xs font-medium text-muted-foreground",
            !item.builtIn && "group-hover/browser-row:hidden group-focus-within/browser-row:hidden",
          )}
        >
          {tabCount}
        </span>
      ) : null}

      {!item.builtIn ? (
        <div className="hidden shrink-0 items-center gap-0.5 group-hover/browser-row:flex group-focus-within/browser-row:flex">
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
                className="inline-flex size-5 items-center justify-center rounded text-muted-foreground hover:bg-background/70 hover:text-foreground"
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
                className="inline-flex size-5 items-center justify-center rounded text-muted-foreground hover:bg-background/70 hover:text-destructive"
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

export function SidebarBrowserMenuButton() {
  const gt = useGT();
  const navigate = useNavigate();
  const { isMobile, setOpenMobile } = useSidebarMobile();
  const pathname = useLocation({ select: (location) => location.pathname });
  const items = useSidebarBrowserStore((state) => state.items);
  const removeItem = useSidebarBrowserStore((state) => state.removeItem);

  const [popoverOpen, setPopoverOpen] = useState(false);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editingItem, setEditingItem] = useState<SidebarBrowserItem | null>(null);

  const isBrowserRoute = pathname.startsWith("/browser/");

  const navigateToBrowser = (browserId: string) => {
    setPopoverOpen(false);
    if (isMobile) setOpenMobile(false);
    void navigate({
      to: "/browser/$browserId",
      params: { browserId },
    });
  };

  const handleRemove = (item: SidebarBrowserItem) => {
    removeItem(item.id);
    if (pathname === `/browser/${item.id}`) {
      setPopoverOpen(false);
      void navigate({
        to: "/browser/$browserId",
        params: { browserId: DEFAULT_SIDEBAR_BROWSER_ID },
      });
    }
  };

  const openAddDialog = () => {
    setPopoverOpen(false);
    setEditingItem(null);
    setDialogOpen(true);
  };

  const openEditDialog = (target: SidebarBrowserItem) => {
    setPopoverOpen(false);
    setEditingItem(target);
    setDialogOpen(true);
  };

  return (
    <SidebarMenuItem className="min-w-0 *:max-w-full">
      <Popover open={popoverOpen} onOpenChange={setPopoverOpen}>
        <SharedTooltipTrigger
          label={gt`Browser`}
          render={
            <PopoverTrigger
              render={
                <SidebarMenuButton
                  size="icon"
                  type="button"
                  isActive={isBrowserRoute}
                  aria-label={gt`Browser`}
                  data-sidebar-browser-trigger
                >
                  <GlobeIcon />
                  {items.length > 1 ? (
                    <span
                      aria-hidden
                      className="absolute right-1 top-1 size-1.5 rounded-full bg-primary ring-2 ring-sidebar"
                    />
                  ) : null}
                </SidebarMenuButton>
              }
            />
          }
        />
        <PopoverPopup
          side="top"
          align="start"
          sideOffset={8}
          padding="compact"
          width="sm"
          data-sidebar-browser-popover
        >
          <div className="mb-1 flex items-center justify-between px-1.5">
            <span className="text-3xs font-semibold tracking-wider text-muted-foreground uppercase">
              <T>Browser</T>
            </span>
            <SharedTooltipTrigger
              label={<T>Add pinned page</T>}
              render={
                <button
                  type="button"
                  aria-label={gt`Add pinned page`}
                  onClick={openAddDialog}
                  className="inline-flex size-5 cursor-pointer items-center justify-center rounded text-muted-foreground transition-colors hover:bg-accent hover:text-accent-foreground"
                />
              }
            >
              <PlusIcon className="size-3.5" />
            </SharedTooltipTrigger>
          </div>
          <div className="flex max-h-72 flex-col gap-0.5 overflow-y-auto">
            {items.map((item) => (
              <SidebarBrowserRow
                key={item.id}
                item={item}
                isActive={pathname === `/browser/${item.id}`}
                onSelect={navigateToBrowser}
                onEdit={openEditDialog}
                onRemove={handleRemove}
              />
            ))}
          </div>
        </PopoverPopup>
      </Popover>

      {dialogOpen ? (
        <SidebarBrowserItemDialog
          key={editingItem?.id ?? "new"}
          open={dialogOpen}
          onOpenChange={setDialogOpen}
          item={editingItem}
          onSaved={(saved) => {
            if (!editingItem) {
              navigateToBrowser(saved.id);
            }
          }}
        />
      ) : null}
    </SidebarMenuItem>
  );
}
