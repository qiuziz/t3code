import { T, useGT } from "gt-react";
import { type FormEvent, useState } from "react";

import {
  normalizeSidebarBrowserUrl,
  type SidebarBrowserItem,
  useSidebarBrowserStore,
} from "~/sidebarBrowserStore";

import { Button } from "../ui/button";
import {
  Dialog,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogPanel,
  DialogPopup,
  DialogTitle,
} from "../ui/dialog";
import { Input } from "../ui/input";

interface SidebarBrowserItemDialogProps {
  readonly open: boolean;
  readonly onOpenChange: (open: boolean) => void;
  readonly item?: SidebarBrowserItem | null;
  readonly onSaved?: (item: SidebarBrowserItem) => void;
}

export function SidebarBrowserItemDialog({
  open,
  onOpenChange,
  item = null,
  onSaved,
}: SidebarBrowserItemDialogProps) {
  const gt = useGT();
  const addItem = useSidebarBrowserStore((state) => state.addItem);
  const updateItem = useSidebarBrowserStore((state) => state.updateItem);
  const [title, setTitle] = useState(() => item?.title ?? "");
  const [url, setUrl] = useState(() => item?.url ?? "");

  const isEditing = item !== null;

  const handleSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const trimmedTitle = title.trim();
    if (!trimmedTitle) return;
    const normalizedUrl = normalizeSidebarBrowserUrl(url);
    if (isEditing && item) {
      updateItem(item.id, { title: trimmedTitle, url: normalizedUrl });
      onSaved?.({ ...item, title: trimmedTitle, url: normalizedUrl });
    } else {
      const created = addItem({ title: trimmedTitle, url: normalizedUrl });
      onSaved?.(created);
    }
    onOpenChange(false);
  };

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogPopup className="max-w-md">
        <form onSubmit={handleSubmit}>
          <DialogHeader>
            <DialogTitle>
              {isEditing ? <T>Edit browser item</T> : <T>New browser item</T>}
            </DialogTitle>
            <DialogDescription>
              <T>
                Pin a dedicated page or create a standalone multi-tab browser workspace in the
                sidebar.
              </T>
            </DialogDescription>
          </DialogHeader>
          <DialogPanel>
            <div className="space-y-3">
              <div className="space-y-1.5">
                <label
                  htmlFor="sidebar-browser-title"
                  className="block text-xs font-medium text-foreground"
                >
                  <T>Name</T>
                </label>
                <Input
                  id="sidebar-browser-title"
                  autoFocus
                  required
                  value={title}
                  onChange={(event) => setTitle(event.target.value)}
                  placeholder={gt`e.g. Brain Workbench, Docs`}
                />
              </div>
              <div className="space-y-1.5">
                <label
                  htmlFor="sidebar-browser-url"
                  className="block text-xs font-medium text-foreground"
                >
                  <T>Home URL (optional)</T>
                </label>
                <Input
                  id="sidebar-browser-url"
                  value={url}
                  onChange={(event) => setUrl(event.target.value)}
                  placeholder={gt`https://example.com`}
                />
                <p className="text-2xs text-muted-foreground">
                  <T>
                    Leave blank for a general browser. With a single loaded page, top chrome hides
                    automatically until you hover the top edge or open a new tab.
                  </T>
                </p>
              </div>
            </div>
          </DialogPanel>
          <DialogFooter>
            <Button type="button" variant="outline" onClick={() => onOpenChange(false)}>
              <T>Cancel</T>
            </Button>
            <Button type="submit" disabled={!title.trim()}>
              {isEditing ? <T>Save</T> : <T>Add</T>}
            </Button>
          </DialogFooter>
        </form>
      </DialogPopup>
    </Dialog>
  );
}
