import { createFileRoute } from "@tanstack/react-router";

import { SidebarBrowserPage } from "../components/browser/SidebarBrowserPage";

function SidebarBrowserRouteComponent() {
  const { browserId } = Route.useParams();
  return <SidebarBrowserPage browserId={browserId} />;
}

export const Route = createFileRoute("/_chat/browser/$browserId")({
  component: SidebarBrowserRouteComponent,
});
