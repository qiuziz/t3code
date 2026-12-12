import { RpcClient, RpcSubscription } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import {
  decodeWorkflowReadDetail, decodeWorkflowReadList, WorkflowReadDetail, WorkflowReadRun, WorkflowReadStep,
  WORKFLOW_READ_LIST, WORKFLOW_READ_RUN,
} from '../model/WorkflowReadModel';
import { IosTheme } from './components/IosTheme';
import { SettingsActionRow, SettingsSectionTitle, SettingsTheme, SettingsValueRow } from './components/SettingsComponents';

interface WorkflowReadRunRequest {
  runId: string;
}

@Component
export struct WorkflowsReadView {
  client: RpcClient | null = null;
  @Prop online: boolean = false;
  @Prop showHeading: boolean = false;
  registerBack: (handler: (() => boolean) | null) => void = (_handler: (() => boolean) | null): void => {};
  @State rows: WorkflowReadRun[] = [];
  @State selectedId: string = '';
  @State detail: WorkflowReadDetail | null = null;
  @State listLoading: boolean = false;
  @State detailLoading: boolean = false;
  @State listError: string = '';
  @State detailError: string = '';
  private epoch: number = 0;
  private detailEpoch: number = 0;
  private stream: RpcSubscription<object> | null = null;
  private listTimer: number = -1;
  private detailTimer: number = -1;

  aboutToAppear(): void {
    this.registerBack((): boolean => this.leaveDetail());
    this.start();
  }

  aboutToDisappear(): void {
    this.registerBack(null);
    this.stop();
  }

  private stop(): void {
    ++this.epoch;
    ++this.detailEpoch;
    if (this.listTimer >= 0) {
      clearTimeout(this.listTimer);
      this.listTimer = -1;
    }
    if (this.detailTimer >= 0) {
      clearTimeout(this.detailTimer);
      this.detailTimer = -1;
    }
    const stream: RpcSubscription<object> | null = this.stream;
    this.stream = null;
    stream?.interrupt();
  }

  private start(): void {
    this.stop();
    this.rows = [];
    this.listError = '';
    const client: RpcClient | null = this.client;
    if (client === null || !this.online) {
      this.listLoading = false;
      this.listError = 'Connect to an environment to read workflows.';
      return;
    }
    this.listLoading = true;
    const epoch: number = this.epoch;
    try {
      const stream: RpcSubscription<object> = client.subscribe<object>(WORKFLOW_READ_LIST, EMPTY_PAYLOAD);
      this.stream = stream;
      stream.done.then((): void => {
        this.finishList(epoch);
      }).catch((_error: Error): void => {
        this.finishList(epoch);
      });
      this.listTimer = setTimeout((): void => {
        if (epoch === this.epoch && this.listLoading) {
          this.finishList(epoch);
          stream.interrupt();
        }
      }, 10000);
      stream.onChunk((value: object): void => {
        if (epoch !== this.epoch || this.stream !== stream) {
          return;
        }
        const rows: WorkflowReadRun[] | null = decodeWorkflowReadList(value);
        if (rows === null) {
          this.finishList(epoch);
          stream.interrupt();
          return;
        }
        clearTimeout(this.listTimer);
        this.listTimer = -1;
        this.rows = rows;
        this.listLoading = false;
      });
    } catch (_caught) {
      this.finishList(epoch);
    }
  }

  private finishList(epoch: number): void {
    if (epoch !== this.epoch) {
      return;
    }
    clearTimeout(this.listTimer);
    this.listTimer = -1;
    this.stream = null;
    this.listLoading = false;
    this.listError = 'Workflows are unavailable on this connection. Check the server version and pairing access.';
  }

  private leaveDetail(): boolean {
    if (this.selectedId.length === 0) {
      return false;
    }
    ++this.detailEpoch;
    clearTimeout(this.detailTimer);
    this.detailTimer = -1;
    this.selectedId = '';
    this.detail = null;
    this.detailLoading = false;
    this.detailError = '';
    return true;
  }

  private async openRun(runId: string): Promise<void> {
    const client: RpcClient | null = this.client;
    if (client === null || !this.online || !this.rows.some((run: WorkflowReadRun): boolean => run.runId === runId)) {
      return;
    }
    ++this.detailEpoch;
    const epoch: number = this.detailEpoch;
    this.selectedId = runId;
    this.detail = null;
    this.detailError = '';
    this.detailLoading = true;
    this.detailTimer = setTimeout((): void => {
      if (this.detailEpoch === epoch) {
        ++this.detailEpoch;
        this.detailLoading = false;
        this.detailError = 'The workflow timeline took too long to load.';
      }
    }, 10000);
    try {
      const request: WorkflowReadRunRequest = { runId: runId };
      const value: object = await client.request(WORKFLOW_READ_RUN, request);
      if (epoch !== this.detailEpoch) {
        return;
      }
      this.detail = decodeWorkflowReadDetail(value, runId);
      if (this.detail === null) {
        this.detailError = 'Could not read the selected workflow timeline.';
      }
    } catch (_caught) {
      if (epoch === this.detailEpoch) {
        this.detailError = 'Could not read the selected workflow timeline.';
      }
    } finally {
      if (epoch === this.detailEpoch) {
        clearTimeout(this.detailTimer);
        this.detailTimer = -1;
        this.detailLoading = false;
      }
    }
  }

  @Builder
  private StatusLine(label: string) {
    Text(label)
      .fontSize(14)
      .fontColor(IosTheme.FOREGROUND_MUTED)
      .width('100%')
      .padding(12);
  }

  @Builder
  private Timeline(detail: WorkflowReadDetail) {
    SettingsSectionTitle({ title: detail.run.title.length > 0 ? detail.run.title : detail.run.workflow });
    SettingsValueRow({ label: detail.run.workflow, value: detail.run.status });
    if (detail.steps.length === 0) {
      this.StatusLine('No steps yet.');
    } else {
      ForEach(detail.steps, (step: WorkflowReadStep) => {
        SettingsValueRow({ label: step.name + ' · ' + step.kind, value: step.status });
        if (step.detail.length > 0) {
          this.StatusLine(step.detail);
        }
      }, (step: WorkflowReadStep, index: number): string => step.startedAt + ':' + step.name + ':' + index);
    }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.showHeading) {
          Text('Workflows')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%');
        }
        if (this.selectedId.length > 0) {
          SettingsActionRow({ title: 'Back to workflow runs', onTap: (): void => { this.leaveDetail(); } });
          if (this.detailLoading) {
            this.StatusLine('Loading workflow timeline…');
          } else if (this.detail !== null) {
            this.Timeline(this.detail);
          } else {
            this.StatusLine(this.detailError);
          }
        } else {
          SettingsSectionTitle({ title: 'Workflow runs · Read-only' });
          if (this.listLoading) {
            this.StatusLine('Loading workflows…');
          } else if (this.listError.length > 0) {
            this.StatusLine(this.listError);
            SettingsActionRow({ title: 'Retry', onTap: (): void => { this.start(); } });
          } else if (this.rows.length === 0) {
            this.StatusLine('No workflow runs in this environment.');
          }
          ForEach(this.rows, (run: WorkflowReadRun) => {
            SettingsActionRow({
              title: (run.title.length > 0 ? run.title : run.workflow) + ' · ' + run.status,
              onTap: (): void => { void this.openRun(run.runId); },
            });
          }, (run: WorkflowReadRun): string => run.runId + ':' + run.status + ':' + run.title);
        }
      }
      .padding(16)
      .width('100%')
      .backgroundColor(SettingsTheme.GROUPED_CARD_BG);
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top);
  }
}

