import { RendererBootChoice, RendererBootPreference, RendererBootMode, RendererRestartResult } from './RendererBootPreference';
import { RendererExternalRouteInbox, RendererExternalRouteKind, RendererExternalRouteWitness,
  RendererExternalRouteNotice } from './RendererExternalRouteInbox';

/** Window-local boot control. No credential, client, thread store or content may enter this slot. */
export class RendererWindowScope {
  private alive: boolean = true;
  private wantedEpoch: number = 0;
  private readonly preference: RendererBootPreference;
  readonly choice: RendererBootChoice;
  private readonly routeInbox = new RendererExternalRouteInbox();
  private readonly generation: number;

  constructor(preference: RendererBootPreference, choice: RendererBootChoice, generation: number) {
    this.preference = preference;
    this.choice = choice;
    this.generation = generation;
    this.routeInbox.begin(generation);
  }

  offerRoute(kind: RendererExternalRouteKind, environmentId: string = '', threadId: string = ''): void {
    if (this.isCurrent() && this.choice.mode === 'rn') {
      this.routeInbox.offer(this.generation, kind, environmentId, threadId);
    }
  }

  consumeRoute(witness: RendererExternalRouteWitness): RendererExternalRouteNotice | null {
    if (!this.isCurrent() || this.choice.mode !== 'rn') { return null; }
    const notice = this.routeInbox.peek(this.generation, witness);
    if (notice === null || !this.routeInbox.ack(this.generation, notice.sequence)) { return null; }
    return notice;
  }

  isCurrent(): boolean { return this.alive && activeScope === this; }
  wantRevision(): number { return this.wantedEpoch; }
  noteExternalWant(): void { this.wantedEpoch += 1; }
  revoke(): void {
    this.alive = false;
    this.routeInbox.revoke(this.generation);
    if (activeScope === this) { activeScope = null; }
  }

  restart(mode: RendererBootMode, checkpoint: () => Promise<boolean>,
    gate: () => boolean): Promise<RendererRestartResult> {
    const revision = this.wantedEpoch;
    return this.preference.restartTo(mode, checkpoint,
      () => this.isCurrent() && revision === this.wantedEpoch && gate());
  }

  firstRnFrame(): Promise<boolean> {
    if (!this.isCurrent()) { return Promise.resolve(false); }
    return this.preference.markRnFirstFrame(this.choice.attemptId);
  }

  sealRnFailure(): Promise<boolean> {
    if (!this.isCurrent()) { return Promise.resolve(false); }
    return this.preference.markRnBootFailed(this.choice.attemptId);
  }
}

let activeScope: RendererWindowScope | null = null;

export function setRendererWindowScope(scope: RendererWindowScope): void {
  activeScope?.revoke();
  activeScope = scope;
}

export function currentRendererWindowScope(): RendererWindowScope | null { return activeScope; }
