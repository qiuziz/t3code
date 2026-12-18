import { RNInstance, RNPackageContext, RNOHPackage, UITurboModuleFactory, UITurboModuleContext } from '@rnoh/react-native-openharmony';
import { EtsUITurboModule } from '@rnoh/react-native-openharmony/ets';
import { common } from '@kit.AbilityKit';
import { OriginalWorkspaceOwnerPort } from '../OriginalWorkspaceWindow';
import { RendererWorkspaceHost } from './RendererWorkspaceHost';
import { OriginalSqliteStore } from './OriginalSqliteStore';
import { RendererWindowScope } from './RendererWindowScope';
import { requireOriginalRendererLaunch } from '../OriginalRendererLaunchGate';
import { OriginalLinkWindow, bindOriginalLinkWindow } from '../originalRuntime/OriginalExpoLinkingPackage';

const NAME: string = 'T3HarmonyRendererWorkspace';
const NOT_CURRENT_JSON: string = '{"ok":false,"error":"not-current"}';

/** The entire JS data authority is this current owner's validated local read. */
class OriginalWorkspaceReadModule extends EtsUITurboModule {
  private readonly owner: OriginalWorkspaceOwner;
  constructor(ctx: UITurboModuleContext, owner: OriginalWorkspaceOwner) {
    super(ctx);
    this.owner = owner;
  }
  originalShellBinding(): string { return this.owner.originalShellBinding(); }
  readOriginalShell(environmentId: string, generation: number): string {
    return this.owner.readOriginalShell(environmentId, generation);
  }
  readOriginalThread(environmentId: string, threadId: string): Promise<string> {
    return this.owner.readOriginalThread(environmentId, threadId);
  }
  readOriginalThreadHistory(environmentId: string, threadId: string, cursor: string): Promise<string> {
    return this.owner.readOriginalThreadHistory(environmentId, threadId, cursor);
  }
  invokeOriginalRpc(environmentId: string, method: string, payloadJson: string): Promise<string> {
    return this.owner.invokeOriginalRpc(environmentId, method, payloadJson);
  }
  sqliteOpen(name: string): Promise<string> {
    return this.owner.sqliteOpen(name);
  }
  sqliteExec(name: string, sql: string): Promise<string> {
    return this.owner.sqliteExec(name, sql);
  }
  sqliteRun(name: string, sql: string, paramsJson: string): Promise<string> {
    return this.owner.sqliteRun(name, sql, paramsJson);
  }
  sqliteQuery(name: string, sql: string, paramsJson: string): Promise<string> {
    return this.owner.sqliteQuery(name, sql, paramsJson);
  }
  sqliteTransaction(name: string, op: string): Promise<string> {
    return this.owner.sqliteTransaction(name, op);
  }
  sqliteClose(name: string): Promise<string> {
    return this.owner.sqliteClose(name);
  }
  restartInArkts(): Promise<string> { return this.owner.restartInArkts(); }
}

class OriginalWorkspaceReadFactory extends UITurboModuleFactory {
  private readonly owner: OriginalWorkspaceOwner;
  constructor(ctx: UITurboModuleContext, owner: OriginalWorkspaceOwner) {
    super(ctx);
    this.owner = owner;
  }
  createTurboModule(name: string): EtsUITurboModule | null {
    return this.hasTurboModule(name) ? new OriginalWorkspaceReadModule(this.ctx, this.owner) : null;
  }
  hasTurboModule(name: string): boolean { return name === NAME && this.owner.isCurrent(); }
}

class OriginalWorkspaceReadPackage extends RNOHPackage {
  private readonly owner: OriginalWorkspaceOwner;
  constructor(ctx: RNPackageContext, owner: OriginalWorkspaceOwner) {
    super(ctx);
    this.owner = owner;
  }
  createUITurboModuleFactory(ctx: UITurboModuleContext): UITurboModuleFactory {
    return new OriginalWorkspaceReadFactory(ctx, this.owner);
  }
}

export class OriginalWorkspaceOwner implements OriginalWorkspaceOwnerPort {
  private readonly scope: RendererWindowScope;
  private readonly host: RendererWorkspaceHost;
  private readonly sqlite: OriginalSqliteStore;
  private instance: RNInstance | null = null;
  private link: OriginalLinkWindow | null = null;
  private revoked: boolean = false;
  private mounted: boolean = false;

  constructor(scope: RendererWindowScope, context: common.UIAbilityContext) {
    requireOriginalRendererLaunch();
    if (scope.choice.mode !== 'rn' || !scope.isCurrent()) { throw new Error('original-owner-not-selected'); }
    this.scope = scope;
    this.host = new RendererWorkspaceHost(scope, context, true);
    this.sqlite = new OriginalSqliteStore(context);
  }

  isCurrent(): boolean { return !this.revoked && this.scope.isCurrent() && this.scope.choice.mode === 'rn'; }

  createPlatformPackages(ctx: RNPackageContext): RNOHPackage[] {
    if (!this.isCurrent()) { throw new Error('original-owner-no-longer-current'); }
    return [new OriginalWorkspaceReadPackage(ctx, this)];
  }

  async prepareRuntime(instance: RNInstance): Promise<boolean> {
    if (!this.isCurrent() || this.instance !== null) { return false; }
    this.instance = instance;
    this.link = bindOriginalLinkWindow(instance, () => this.isCurrent() && this.instance === instance);
    return this.link !== null;
  }

  originalContentBecameVisible(): void {
    if (!this.isCurrent() || this.instance === null || this.mounted) { return; }
    this.mounted = true;
    this.link?.rootReady();
    // Native visibility only; arbitrary JavaScript cannot claim an owner's mount.
    this.host.frameMounted();
  }

  frameReady(): boolean { return this.isCurrent() && this.mounted; }
  onForeground(backgroundMs: number): void { if (this.isCurrent()) { this.host.onForeground(backgroundMs); } }
  originalShellBinding(): string { return this.frameReady() ? this.host.originalShellBinding() : ''; }
  readOriginalShell(environmentId: string, generation: number): string {
    return this.frameReady() ? this.host.readOriginalShell(environmentId, generation) : '';
  }
  readOriginalThread(environmentId: string, threadId: string): Promise<string> {
    return this.frameReady() ? this.host.readOriginalThread(environmentId, threadId) : Promise.resolve('');
  }
  readOriginalThreadHistory(environmentId: string, threadId: string, cursor: string): Promise<string> {
    return this.frameReady() ? this.host.readOriginalThreadHistory(environmentId, threadId, cursor) : Promise.resolve('');
  }
  invokeOriginalRpc(environmentId: string, method: string, payloadJson: string): Promise<string> {
    return this.frameReady() ? this.host.invokeOriginalRpc(environmentId, method, payloadJson) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteOpen(name: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.open(name) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteExec(name: string, sql: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.exec(name, sql) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteRun(name: string, sql: string, paramsJson: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.run(name, sql, paramsJson) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteQuery(name: string, sql: string, paramsJson: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.query(name, sql, paramsJson) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteTransaction(name: string, op: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.transaction(name, op) : Promise.resolve(NOT_CURRENT_JSON);
  }
  sqliteClose(name: string): Promise<string> {
    return this.isCurrent() ? this.sqlite.close(name) : Promise.resolve(NOT_CURRENT_JSON);
  }
  restartInArkts(): Promise<string> {
    return this.frameReady() ? this.host.restartInArkts() : Promise.resolve('not-current');
  }
  revokeRendererAccess(): void {
    this.revoked = true;
    this.link?.detach();
    this.link = null;
    this.instance = null;
    this.sqlite.closeAll();
    this.host.close();
  }
}
