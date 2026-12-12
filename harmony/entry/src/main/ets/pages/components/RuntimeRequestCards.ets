import { pasteboard } from '@kit.BasicServicesKit';
import { PendingRuntimeRequestView } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { SubagentRowItem } from './SubagentPresentation';
import { SubagentRowView } from './ThreadViewComponents';

export interface ThreadAgentSummaryItem {
  id: string;
  threadId: string;
  title: string;
  status: string;
  detail: string;
}

@Component
export struct SecretRequestCard {
  @Prop request: PendingRuntimeRequestView = {
    requestId: '',
    nodeId: '',
    kind: 'secret',
    category: 'user_input',
    status: 'pending',
    createdAt: '',
    responseCapability: 'live',
    supportsFeedback: false,
    dismissible: true,
    title: '',
    prompt: '',
    command: '',
    reason: '',
    appName: '',
    options: [],
    questions: [],
  };
  @Prop canRespond: boolean = true;

  onSubmit: (requestId: string, answers: Record<string, Object>) => Promise<void> =
    async (): Promise<void> => {};
  onDismiss: (requestId: string) => Promise<void> = async (): Promise<void> => {};

  @State secretValue: string = '';
  @State busy: boolean = false;
  @State errorText: string = '';

  private submitSecret(): void {
    const trimmed: string = this.secretValue.trim();
    if (trimmed.length === 0 || this.busy || !this.canRespond) {
      return;
    }
    this.busy = true;
    this.errorText = '';
    const answers: Record<string, Object> = {};
    const key: string = this.request.questions.length > 0 ? this.request.questions[0].id : 'secret';
    answers[key] = trimmed;
    this.onSubmit(this.request.requestId, answers).then((): void => {
      this.secretValue = '';
      this.busy = false;
    }).catch((_caught: Object): void => {
      this.busy = false;
      this.errorText = 'Failed to submit secret.';
    });
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('🔒')
          .fontSize(14);
        Text(this.request.title.length > 0 ? this.request.title : 'Secret required')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(2);
      }
      .width('100%');

      if (this.request.prompt.length > 0) {
        Text(this.request.prompt)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      TextInput({ placeholder: 'Enter secret value', text: this.secretValue })
        .type(InputType.Password)
        .width('100%')
        .height(40)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .backgroundColor(IosTheme.SCREEN_BG)
        .borderRadius(10)
        .border({ width: 1, color: IosTheme.BORDER })
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.secretValue = value;
        });

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(12)
          .fontColor(IosTheme.DANGER_FG)
          .width('100%');
      }

      Row({ space: 8 }) {
        if (this.request.dismissible) {
          Button('Dismiss')
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .enabled(this.canRespond && !this.busy)
            .onClick(() => {
              this.busy = true;
              void this.onDismiss(this.request.requestId).finally((): void => {
                this.busy = false;
              });
            });
        }
        Button(this.busy ? 'Submitting…' : 'Submit')
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .enabled(this.canRespond && !this.busy && this.secretValue.trim().length > 0)
          .onClick(() => {
            this.submitSecret();
          });
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER });
  }
}

@Component
export struct LinkRequestCard {
  @Prop request: PendingRuntimeRequestView = {
    requestId: '',
    nodeId: '',
    kind: 'link',
    category: 'approval',
    status: 'pending',
    createdAt: '',
    responseCapability: 'live',
    supportsFeedback: false,
    dismissible: true,
    title: '',
    prompt: '',
    command: '',
    reason: '',
    appName: '',
    options: [],
    questions: [],
  };
  @Prop canRespond: boolean = true;

  onRespond: (requestId: string, decision: string, feedback: string) => Promise<void> =
    async (): Promise<void> => {};

  @State busy: boolean = false;
  @State copied: boolean = false;

  private extractedUrl(): string {
    const hay: string = `${this.request.command} ${this.request.prompt} ${this.request.reason}`;
    const match: RegExpMatchArray | null = hay.match(/https?:\/\/[^\s"'<>]+/i);
    return match !== null && match.length > 0 ? match[0] : '';
  }

  private copyLink(): void {
    const url: string = this.extractedUrl();
    if (url.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.copied = true;
    } catch (_caught) {
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('🔗')
          .fontSize(14);
        Text(this.request.title.length > 0 ? this.request.title : 'External verification required')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(2);
      }
      .width('100%');

      if (this.request.prompt.length > 0) {
        Text(this.request.prompt)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      if (this.extractedUrl().length > 0) {
        Text(this.extractedUrl())
          .fontSize(12)
          .fontColor(IosTheme.PRIMARY)
          .fontFamily('monospace')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding(8)
          .borderRadius(8)
          .backgroundColor(IosTheme.SUBTLE_BG)
          .copyOption(CopyOptions.LocalDevice);
      }

      Row({ space: 8 }) {
        if (this.extractedUrl().length > 0) {
          Button(this.copied ? 'Copied' : 'Copy link')
            .layoutWeight(1)
            .height(36)
            .fontSize(13)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick(() => {
              this.copyLink();
            });
        }
        Button('Cancel')
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.canRespond && !this.busy)
          .onClick(() => {
            this.busy = true;
            void this.onRespond(this.request.requestId, 'decline', '').finally((): void => {
              this.busy = false;
            });
          });
        Button(this.busy ? 'Sending…' : 'Continue')
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .enabled(this.canRespond && !this.busy)
          .onClick(() => {
            this.busy = true;
            void this.onRespond(this.request.requestId, 'accept', '').finally((): void => {
              this.busy = false;
            });
          });
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER });
  }
}

@Component
export struct FeedbackRequestCard {
  @Prop request: PendingRuntimeRequestView = {
    requestId: '',
    nodeId: '',
    kind: 'feedback',
    category: 'approval',
    status: 'pending',
    createdAt: '',
    responseCapability: 'live',
    supportsFeedback: true,
    dismissible: true,
    title: '',
    prompt: '',
    command: '',
    reason: '',
    appName: '',
    options: [],
    questions: [],
  };
  @Prop canRespond: boolean = true;

  onRespond: (requestId: string, decision: string, feedback: string) => Promise<void> =
    async (): Promise<void> => {};

  @State rating: number = 0;
  @State note: string = '';
  @State busy: boolean = false;

  build() {
    Column({ space: 10 }) {
      Text(this.request.title.length > 0 ? this.request.title : 'Feedback requested')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%');

      if (this.request.prompt.length > 0) {
        Text(this.request.prompt)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      Row({ space: 8 }) {
        ForEach([1, 2, 3, 4, 5], (star: number) => {
          Text(star <= this.rating ? '★' : '☆')
            .fontSize(22)
            .fontColor(star <= this.rating ? IosTheme.AMBER : IosTheme.FOREGROUND_TERTIARY)
            .padding({ left: 4, right: 4 })
            .onClick(() => {
              this.rating = star;
            });
        }, (star: number): string => `${star}`);
      }
      .width('100%');

      TextInput({ placeholder: 'Optional note…', text: this.note })
        .width('100%')
        .height(38)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .backgroundColor(IosTheme.SCREEN_BG)
        .borderRadius(10)
        .border({ width: 1, color: IosTheme.BORDER })
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.note = value;
        });

      Row({ space: 8 }) {
        Button('Skip')
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.canRespond && !this.busy)
          .onClick(() => {
            this.busy = true;
            void this.onRespond(this.request.requestId, 'decline', '').finally((): void => {
              this.busy = false;
            });
          });
        Button(this.busy ? 'Sending…' : 'Send feedback')
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .enabled(this.canRespond && !this.busy && (this.rating > 0 || this.note.trim().length > 0))
          .onClick(() => {
            this.busy = true;
            const summary: string = this.rating > 0
              ? `Rating: ${this.rating}/5${this.note.trim().length > 0 ? ` — ${this.note.trim()}` : ''}`
              : this.note.trim();
            void this.onRespond(this.request.requestId, 'accept', summary).finally((): void => {
              this.busy = false;
            });
          });
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER });
  }
}

@Component
export struct ThreadAgentsSheet {
  @Prop agents: SubagentRowItem[] = [];
  onOpenSubagent: (threadId: string) => void = (_threadId: string): void => {};
  onClose: () => void = (): void => {};

  build() {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        Text('Agents')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Row() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onClose();
        });
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 12 })
      .alignItems(VerticalAlign.Center);

      Divider().strokeWidth('1px').color(IosTheme.BORDER_SUBTLE);

      if (this.agents.length === 0) {
        Text('No agents in this turn.')
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .padding({ top: 32, bottom: 24 });
      } else {
        Scroll() {
          Column({ space: 0 }) {
            ForEach(this.agents, (agent: SubagentRowItem, idx: number) => {
              Column() {
                if (idx > 0) {
                  Divider().strokeWidth('1px').color(IosTheme.BORDER_SUBTLE);
                }
                SubagentRowView({
                  agent: agent,
                  compact: true,
                  onOpen: (threadId: string): void => {
                    this.onClose();
                    this.onOpenSubagent(threadId);
                  },
                });
              }
              .width('100%');
            }, (agent: SubagentRowItem): string => `sheet:${agent.id}:${agent.status}`);
          }
          .width('100%')
          .padding({ left: 20, right: 20, bottom: 24 });
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
