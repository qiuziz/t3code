/**
 * Native UI event-loop guard for the one handoff cache. A verified checkpoint is
 * pinned before any async preference write. Drafts, connection and reducer remain live.
 */
export class RendererSessionCacheFence {
  private sequence: number = 0;
  private pin: number = 0;

  checkpoint(write: () => boolean): number {
    if (this.pin !== 0 || !Number.isSafeInteger(this.sequence + 1) || !write()) { return 0; }
    this.sequence += 1;
    this.pin = this.sequence;
    return this.pin;
  }

  canRefresh(): boolean { return this.pin === 0; }
  holds(token: number): boolean { return token > 0 && token === this.pin; }

  release(token: number): boolean {
    if (!this.holds(token)) { return false; }
    this.pin = 0;
    return true;
  }
}
