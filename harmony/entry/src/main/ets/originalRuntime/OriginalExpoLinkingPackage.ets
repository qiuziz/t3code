import { RNInstance, RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

// Internally validated domain intent only. No OS Want, URI string, pairing code, token,
// project/session ID, or arbitrary params cross this boundary.
export enum OriginalLocalRoute { About = 1, Appearance = 2 }
class OriginalUrlEvent {
  readonly url: string;
  constructor(url: string) { this.url = url; }
}
class LinkLease {
  readonly instance: RNInstance;
  readonly current: () => boolean;
  ready: boolean = false;
  cold: string | null = null;
  last: string | null = null;
  live: boolean = true;
  constructor(instance: RNInstance, current: () => boolean) { this.instance = instance; this.current = current; }
  valid(): boolean { return this.live && this.current(); }
}
const leases: Map<RNInstance, LinkLease> = new Map<RNInstance, LinkLease>();
export class OriginalLinkWindow {
  private readonly lease: LinkLease;

  constructor(lease: LinkLease) { this.lease = lease; }

  acceptValidated(route: OriginalLocalRoute): boolean {
    const lease = this.lease;
    if (!lease.valid()) { return false; }
    const url: string | null = route === OriginalLocalRoute.About ? 't3code://settings/about' :
      route === OriginalLocalRoute.Appearance ? 't3code://settings/appearance' : null;
    if (url === null) { return false; }
    if (!lease.ready) {
      if (lease.cold !== null) { return false; }
      lease.cold = url;
      lease.last = url;
    } else {
      lease.last = url;
      lease.instance.emitDeviceEvent('url', new OriginalUrlEvent(url));
      lease.instance.emitDeviceEvent('T3OriginalExpoLinking::onURLReceived', new OriginalUrlEvent(url));
    }
    return true;
  }

  rootReady(): void {
    if (this.lease.valid()) { this.lease.ready = true; }
  }

  detach(): void {
    const lease = this.lease;
    lease.live = false;
    lease.cold = null;
    lease.last = null;
    if (leases.get(lease.instance) === lease) { leases.delete(lease.instance); }
  }
}

export function bindOriginalLinkWindow(owner: RNInstance, current: () => boolean): OriginalLinkWindow | null {
  if (leases.has(owner) || !current()) { return null; }
  const lease = new LinkLease(owner, current);
  leases.set(owner, lease);
  return new OriginalLinkWindow(lease);
}
class OriginalExpoLinking extends UITurboModule {
  getLinkingURL(): string | null {
    const lease=leases.get(this.ctx.rnInstance);
    return lease?.valid() ? lease.last : null;
  }
  getInitialURL(): string | null {
    const lease=leases.get(this.ctx.rnInstance);
    return lease?.valid() ? lease.cold : null;
  }
  clearInitialURL(): void {
    const lease=leases.get(this.ctx.rnInstance);
    if (lease?.valid()) { lease.cold=null; lease.last=null; }
  }
}
export class OriginalExpoLinkingPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('ExpoLinking', (ctx: UITurboModuleContext) => new OriginalExpoLinking(ctx));
    return factories;
  }
}
