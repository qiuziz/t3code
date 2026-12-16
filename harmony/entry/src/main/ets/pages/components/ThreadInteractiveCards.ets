/**
 * The cards a thread shows above its composer: approvals, questions, proposed
 * plans and the queue. They mirror the iOS client's PendingApprovalCard,
 * PendingUserInputCard, ProposedPlanCard and ThreadQueueControl, so the user
 * answers the same run from either client.
 */
import {
  ApprovalOptionView,
  PendingRuntimeRequestView,
  ProposedPlanView,
  QueuedRunView,
  TodoStepView,
  UserInputOptionView,
  UserInputQuestionView,
} from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { MarkdownMessageContent } from './ThreadViewComponents';
import { NativeIcon, NativeIcons } from './NativeIcons';

/** Long queued text is summarized; the editor keeps the full text. */
const QUEUE_SUMMARY_MAX_LENGTH: number = 120;

function firstLineText(text: string): string {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const newlineAt: number = trimmed.indexOf('\n');
  const line: string = newlineAt < 0 ? trimmed : trimmed.substring(0, newlineAt);
  if (line.length <= QUEUE_SUMMARY_MAX_LENGTH) {
    return line;
  }
  return `${line.substring(0, QUEUE_SUMMARY_MAX_LENGTH)}…`;
}

function defaultApprovalOptions(): ApprovalOptionView[] {
  return [
    { decision: 'accept', label: 'Approve', warning: '' },
    { decision: 'acceptForSession', label: 'Allow for session', warning: '' },
    { decision: 'decline', label: 'Decline', warning: '' },
  ];
}

function optionToneBackground(decision: string): string {
  if (decision === 'accept') {
    return IosTheme.PRIMARY;
  }
  if (decision === 'decline' || decision === 'cancel') {
    return IosTheme.DANGER_BG;
  }
  return IosTheme.ROW_HOVER_BG;
}

function optionToneForeground(decision: string): string {
  if (decision === 'accept') {
    return IosTheme.PRIMARY_FOREGROUND;
  }
  if (decision === 'decline' || decision === 'cancel') {
    return IosTheme.DANGER_FG;
  }
  return IosTheme.FOREGROUND;
}

/** The card a run shows while it waits for an approval decision. */
@Component
export struct PendingApprovalCard {
  @Prop @Watch('onRequestChanged') request: PendingRuntimeRequestView | null = null;
  @Prop @Watch('onSubmittingChanged') submitting: boolean = false;
  /** iOS responseCapability === "live" (PendingApprovalCard.tsx:44). */
  @Prop canRespond: boolean = true;
  /** iOS canOperateThread (PendingApprovalCard.tsx:136, 143-147). */
  @Prop canOperate: boolean = true;
  @Prop offline: boolean = false;
  @State feedback: string = '';
  @State localBusy: boolean = false;
  @State lastRequestId: string = '';
  onRespond: (requestId: string, decision: string, feedback: string) => Promise<void> =
    async (_requestId: string, _decision: string, _feedback: string): Promise<void> => {};

  private onRequestChanged(): void {
    const requestId: string = this.request !== null ? this.request.requestId : '';
    if (requestId !== this.lastRequestId) {
      this.lastRequestId = requestId;
      this.feedback = '';
      this.localBusy = false;
    }
  }

  private onSubmittingChanged(): void {
    if (!this.submitting) {
      this.localBusy = false;
    }
  }

  private options(): ApprovalOptionView[] {
    const request: PendingRuntimeRequestView | null = this.request;
    if (request === null || request.options.length === 0) {
      return defaultApprovalOptions();
    }
    return request.options;
  }

  private busy(): boolean {
    return this.submitting || this.localBusy || !this.canRespond || !this.canOperate || this.offline;
  }

  private warningText(): string {
    const options: ApprovalOptionView[] = this.options();
    for (let i: number = 0; i < options.length; i++) {
      if (options[i].warning.length > 0) {
        return options[i].warning;
      }
    }
    return '';
  }

  private commandText(): string {
    return this.request !== null ? this.request.command : '';
  }

  private promptText(): string {
    return this.request !== null ? this.request.prompt : '';
  }

  private reasonText(): string {
    return this.request !== null ? this.request.reason : '';
  }

  private supportsFeedback(): boolean {
    return this.request !== null && this.request.supportsFeedback;
  }

  private async respond(decision: string): Promise<void> {
    const request: PendingRuntimeRequestView | null = this.request;
    if (request === null || this.busy()) {
      return;
    }
    this.localBusy = true;
    try {
      await this.onRespond(request.requestId, decision, this.feedback);
    } finally {
      this.localBusy = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      // iOS PendingApprovalCard.tsx:53-55: font-t3-bold text-2xs uppercase tracking-[1.1px].
      Text('APPROVAL NEEDED')
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1.1)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');

      Text(this.request !== null ? this.request.title : '')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%');

      if (this.commandText().length > 0) {
        Scroll() {
          Text(this.commandText())
            .fontSize(12)
            .lineHeight(18)
            .fontFamily('monospace')
            .fontColor(IosTheme.FOREGROUND)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%');
        }
        .width('100%')
        .constraintSize({ maxHeight: 140 })
        .scrollBar(BarState.Auto)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(8)
        .backgroundColor(IosTheme.SUBTLE_BG)
        .clip(true);
      }

      if (this.promptText().length > 0 && this.promptText() !== this.commandText()) {
        Text(this.promptText())
          .fontSize(13)
          .lineHeight(19)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      if (this.reasonText().length > 0) {
        Text(this.reasonText())
          .fontSize(12)
          .lineHeight(17)
          .fontColor(IosTheme.WARNING_FG)
          .width('100%');
      }

      if (!this.canRespond) {
        Text('The provider process for this request is no longer available. Interrupt or restart the run to continue.')
          .fontSize(14)
          .lineHeight(20)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      if (this.warningText().length > 0) {
        Text(this.warningText())
          .fontSize(12)
          .lineHeight(17)
          .fontColor(IosTheme.WARNING_FG)
          .width('100%');
      }

      // iOS PendingApprovalCard.tsx:124-141: one full-width button per option, stacked.
      Column({ space: 8 }) {
        ForEach(
          this.options(),
          (option: ApprovalOptionView) => {
            Button(option.label.length > 0 ? option.label : option.decision)
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .borderRadius(10)
              .backgroundColor(optionToneBackground(option.decision))
              .fontColor(optionToneForeground(option.decision))
              .opacity(this.busy() ? 0.5 : 1)
              .enabled(!this.busy())
              .onClick(() => {
                this.respond(option.decision).catch(() => {});
              });
          },
          (option: ApprovalOptionView): string => option.decision,
        );
      }
      .width('100%');

      if (!this.canOperate) {
        Text('This connection cannot respond to approvals.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }
}

/** The card a run shows while it waits for the user to answer its questions. */
@Component
export struct PendingUserInputCard {
  @Prop @Watch('onRequestChanged') request: PendingRuntimeRequestView | null = null;
  @Prop @Watch('onSubmittingChanged') submitting: boolean = false;
  /** iOS responseCapability === "live". */
  @Prop canRespond: boolean = true;
  /** iOS canOperateThread (PendingUserInputCard.tsx:184, 393, 407-411). */
  @Prop canOperate: boolean = true;
  @Prop offline: boolean = false;
  /** iOS onStopThread: the Stop pill beside Submit and on the collapsed bar (PendingUserInputCard.tsx:178-187). */
  onStop: (() => void) | null = null;
  /** Selected option values, encoded `questionId\u0001value`. */
  @State selectedValues: string[] = [];
  /** Custom answers, encoded `questionId\u0001text`. */
  @State customAnswers: string[] = [];
  @State collapsed: boolean = false;
  @State localBusy: boolean = false;
  @State lastRequestId: string = '';
  onSubmit: (requestId: string, answers: Record<string, Object>) => Promise<void> =
    async (_requestId: string, _answers: Record<string, Object>): Promise<void> => {};
  onDismiss: (requestId: string) => Promise<void> = async (_requestId: string): Promise<void> => {};

  private onRequestChanged(): void {
    const requestId: string = this.request !== null ? this.request.requestId : '';
    if (requestId !== this.lastRequestId) {
      this.lastRequestId = requestId;
      this.selectedValues = [];
      this.customAnswers = [];
      this.localBusy = false;
    }
  }

  private onSubmittingChanged(): void {
    if (!this.submitting) {
      this.localBusy = false;
    }
  }

  private busy(): boolean {
    return this.submitting || this.localBusy || !this.canRespond;
  }

  private questions(): UserInputQuestionView[] {
    return this.request !== null ? this.request.questions : [];
  }

  private dismissible(): boolean {
    return this.request !== null && this.request.dismissible;
  }

  private valueKey(questionId: string, value: string): string {
    return `${questionId}\u0001${value}`;
  }

  private customKey(questionId: string, text: string): string {
    return `${questionId}\u0001${text}`;
  }

  private isSelected(questionId: string, value: string): boolean {
    return this.selectedValues.indexOf(this.valueKey(questionId, value)) >= 0;
  }

  private selectedFor(questionId: string): string[] {
    const prefix: string = `${questionId}\u0001`;
    const out: string[] = [];
    for (let i: number = 0; i < this.selectedValues.length; i++) {
      const entry: string = this.selectedValues[i];
      if (entry.startsWith(prefix)) {
        out.push(entry.substring(prefix.length));
      }
    }
    return out;
  }

  private customFor(questionId: string): string {
    const prefix: string = `${questionId}\u0001`;
    for (let i: number = 0; i < this.customAnswers.length; i++) {
      const entry: string = this.customAnswers[i];
      if (entry.startsWith(prefix)) {
        return entry.substring(prefix.length);
      }
    }
    return '';
  }

  private setCustomAnswer(questionId: string, text: string): void {
    const prefix: string = `${questionId}\u0001`;
    const next: string[] = [];
    for (let i: number = 0; i < this.customAnswers.length; i++) {
      if (!this.customAnswers[i].startsWith(prefix)) {
        next.push(this.customAnswers[i]);
      }
    }
    if (text.length > 0) {
      next.push(this.customKey(questionId, text));
    }
    this.customAnswers = next;
    // A custom answer replaces the picked options, as the user is overriding them.
    if (text.length > 0) {
      this.selectedValues = this.withoutSelectionOf(questionId, []);
    }
  }

  private toggleOption(question: UserInputQuestionView, value: string): void {
    if (this.busy()) {
      return;
    }
    const key: string = this.valueKey(question.id, value);
    const already: boolean = this.selectedValues.indexOf(key) >= 0;
    if (question.multiSelect) {
      if (already) {
        const next: string[] = [];
        for (let i: number = 0; i < this.selectedValues.length; i++) {
          if (this.selectedValues[i] !== key) {
            next.push(this.selectedValues[i]);
          }
        }
        this.selectedValues = next;
      } else {
        this.selectedValues = this.selectedValues.concat([key]);
      }
    } else {
      // A single-choice question replaces only its own answer.
      this.selectedValues = this.withoutSelectionOf(question.id, already ? [] : [key]);
    }
    // Picking an option replaces the written answer of the same question.
    this.clearCustomAnswer(question.id);
  }

  /** The kept selections without the ones of one question, plus the given ones. */
  private withoutSelectionOf(questionId: string, kept: string[]): string[] {
    const prefix: string = `${questionId}\u0001`;
    const next: string[] = [];
    for (let i: number = 0; i < this.selectedValues.length; i++) {
      if (!this.selectedValues[i].startsWith(prefix)) {
        next.push(this.selectedValues[i]);
      }
    }
    for (let i: number = 0; i < kept.length; i++) {
      next.push(kept[i]);
    }
    return next;
  }

  private clearCustomAnswer(questionId: string): void {
    const prefix: string = `${questionId}\u0001`;
    const next: string[] = [];
    for (let i: number = 0; i < this.customAnswers.length; i++) {
      if (!this.customAnswers[i].startsWith(prefix)) {
        next.push(this.customAnswers[i]);
      }
    }
    this.customAnswers = next;
  }

  private questionAnswered(question: UserInputQuestionView): boolean {
    if (this.customFor(question.id).trim().length > 0) {
      return true;
    }
    return this.selectedFor(question.id).length > 0;
  }

  private canSubmit(): boolean {
    const request: PendingRuntimeRequestView | null = this.request;
    if (request === null || this.busy() || !this.canOperate || this.offline) {
      return false;
    }
    for (let i: number = 0; i < this.questions().length; i++) {
      const question: UserInputQuestionView = this.questions()[i];
      if (question.required && !this.questionAnswered(question)) {
        return false;
      }
    }
    return this.questions().length > 0;
  }

  private async submit(): Promise<void> {
    const request: PendingRuntimeRequestView | null = this.request;
    if (request === null || !this.canSubmit()) {
      return;
    }
    const answers: Record<string, Object> = {};
    for (let i: number = 0; i < this.questions().length; i++) {
      const question: UserInputQuestionView = this.questions()[i];
      const custom: string = this.customFor(question.id).trim();
      const selected: string[] = this.selectedFor(question.id);
      if (custom.length > 0) {
        answers[question.id] = custom;
      } else if (question.multiSelect) {
        answers[question.id] = selected;
      } else if (selected.length > 0) {
        answers[question.id] = selected[0];
      } else if (!question.required) {
        answers[question.id] = '';
      }
    }
    this.localBusy = true;
    try {
      await this.onSubmit(request.requestId, answers);
    } finally {
      this.localBusy = false;
    }
  }

  private async dismiss(): Promise<void> {
    const request: PendingRuntimeRequestView | null = this.request;
    if (request === null || this.busy()) {
      return;
    }
    this.localBusy = true;
    try {
      await this.onDismiss(request.requestId);
    } finally {
      this.localBusy = false;
    }
  }

  private isGenericQuestionText(text: string): boolean {
    const t: string = text.trim().toLowerCase();
    return t.length === 0 || t === 'input requested' || t === 'input needed';
  }

  private isCompanionTextOnlyQuestion(question: UserInputQuestionView): boolean {
    return question.options.length === 0 && question.allowCustomAnswer;
  }

  private displayQuestionHeader(question: UserInputQuestionView): string {
    if (this.isCompanionTextOnlyQuestion(question)) {
      return '';
    }
    const header: string = question.header.trim();
    const q: string = question.question.trim();
    if (header.length === 0 || this.isGenericQuestionText(q) || header === q) {
      return '';
    }
    return header;
  }

  private displayQuestionTitle(question: UserInputQuestionView): string {
    if (this.isCompanionTextOnlyQuestion(question)) {
      return '';
    }
    const q: string = question.question.trim();
    const header: string = question.header.trim();
    if (!this.isGenericQuestionText(q)) {
      return q;
    }
    return header.length > 0 ? header : q;
  }

  private customInputPlaceholder(question: UserInputQuestionView): string {
    if (this.isCompanionTextOnlyQuestion(question)) {
      const header: string = question.header.trim();
      if (header.length > 0) {
        return header;
      }
      const q: string = question.question.trim();
      if (!this.isGenericQuestionText(q)) {
        return q;
      }
    }
    return question.multiSelect ? 'Or write another answer' : 'Or write an answer';
  }

  private visibleQuestionCount(): number {
    let count: number = 0;
    const list: UserInputQuestionView[] = this.questions();
    for (let i: number = 0; i < list.length; i++) {
      if (!this.isCompanionTextOnlyQuestion(list[i])) {
        count += 1;
      }
    }
    return count > 0 ? count : list.length;
  }

  @Builder
  private QuestionOptionRow(question: UserInputQuestionView, option: UserInputOptionView) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(option.label)
          .fontSize(16)
          .lineHeight(22)
          .fontColor(IosTheme.FOREGROUND)
          .wordBreak(WordBreak.BREAK_WORD)
          .width('100%');
        if (option.description.trim().length > 0 && option.description.trim() !== option.label.trim()) {
          Text(option.description.trim())
            .fontSize(13)
            .lineHeight(18)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .wordBreak(WordBreak.BREAK_WORD)
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      // iOS: a semibold checkmark only on the selected row (PendingUserInputCard.tsx:336-350).
      Stack({ alignContent: Alignment.Center }) {
        if (this.isSelected(question.id, option.value)) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor([IosTheme.PRIMARY]);
        }
      }
      .width(24)
      .height(24);
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.busy() ? 0.45 : 1)
    .onClick(() => {
      this.toggleOption(question, option.value);
    });
  }

  @Builder
  StopPill(size: number) {
    // iOS ControlPill icon "stop.fill", variant danger (PendingUserInputCard.tsx:178-187).
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Row()
        .width(11)
        .height(11)
        .borderRadius(2)
        .backgroundColor(IosTheme.DANGER_FG);
    }
    .width(size)
    .height(size)
    .backgroundColor(IosTheme.DANGER_BG)
    .opacity(this.canOperate && !this.offline ? 1 : 0.45)
    .enabled(this.canOperate && !this.offline)
    .onClick(() => {
      const stop: (() => void) | null = this.onStop;
      if (stop !== null) {
        stop();
      }
    });
  }

  build() {
    if (this.collapsed) {
      // iOS collapsed bar (PendingUserInputCard.tsx:188-233): label, count, chevron.up, Stop.
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Text('USER INPUT NEEDED')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.1)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          Text(`${this.visibleQuestionCount()} ${this.visibleQuestionCount() === 1 ? 'question' : 'questions'}`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          SymbolGlyph($r('sys.symbol.chevron_up'))
            .fontSize(12)
            .fontColor([IosTheme.FOREGROUND_MUTED]);
        }
        .layoutWeight(1)
        .height(40)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.collapsed = false;
        });
        if (this.onStop !== null) {
          this.StopPill(36);
        }
      }
      .width('100%')
      .padding({ left: 16, right: 6, top: 6, bottom: 6 })
      .borderRadius(28)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .alignItems(VerticalAlign.Center);
    } else {
      Column({ space: 10 }) {
        // iOS expanded card has no title row; it opens on the questions (PendingUserInputCard.tsx:236-262).
        if (!this.canRespond) {
          Text('The provider process for this request is no longer available. Interrupt or restart the run to continue.')
            .fontSize(14)
            .lineHeight(20)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
        }

        if (this.questions().length > 0) {
          Scroll() {
            Column({ space: 10 }) {
              ForEach(
                this.questions(),
                (question: UserInputQuestionView, qIdx: number) => {
                  Column({ space: 7 }) {
                    // iOS PendingUserInputCard.tsx:264-286: question, then header footnote, then "Select all that apply".
                    if (this.displayQuestionTitle(question).length > 0) {
                      Text(this.displayQuestionTitle(question))
                        .fontSize(15)
                        .lineHeight(21)
                        .fontColor(IosTheme.FOREGROUND)
                        .wordBreak(WordBreak.BREAK_WORD)
                        .width('100%');
                    }
                    if (this.displayQuestionHeader(question).length > 0) {
                      Text(this.displayQuestionHeader(question))
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(IosTheme.FOREGROUND_MUTED)
                        .width('100%');
                    }
                    if (question.multiSelect) {
                      Text('Select all that apply')
                        .fontSize(13)
                        .fontColor(IosTheme.FOREGROUND_MUTED)
                        .width('100%');
                    }

                    if (question.options.length > 0) {
                      // iOS ListSection (ListSection.tsx:33-40): one grouped-card block, rows split by border-subtle.
                      Column() {
                        ForEach(
                          question.options,
                          (option: UserInputOptionView, index: number) => {
                            if (index > 0) {
                              Divider().strokeWidth(1).color(IosTheme.BORDER_SUBTLE);
                            }
                            this.QuestionOptionRow(question, option);
                          },
                          (option: UserInputOptionView): string => `${question.id}:${option.value}`,
                        );
                      }
                      .width('100%')
                      .borderRadius(24)
                      .clip(true)
                      .backgroundColor(IosTheme.SUBTLE_STRONG_BG);
                    }

                    if (question.allowCustomAnswer) {
                      TextInput({
                        placeholder: this.customInputPlaceholder(question),
                        text: this.customFor(question.id),
                      })
                        .width('100%')
                        .height(38)
                        .fontSize(13)
                        .fontColor(IosTheme.FOREGROUND)
                        .placeholderColor(IosTheme.FOREGROUND_MUTED)
                        .backgroundColor(IosTheme.SUBTLE_BG)
                        .borderRadius(10)
                        .border({ width: 1, color: IosTheme.BORDER })
                        .padding({ left: 12, right: 12 })
                        .enabled(!this.busy())
                        .onChange((value: string): void => {
                          this.setCustomAnswer(question.id, value);
                        });
                    }
                  }
                  .width('100%')
                  .padding({ top: qIdx > 0 && !this.isCompanionTextOnlyQuestion(question) ? 4 : 0 })
                  .alignItems(HorizontalAlign.Start);
                },
                (question: UserInputQuestionView): string => question.id,
              );
            }
            .width('100%')
            .padding({ bottom: 2 });
          }
          .width('100%')
          .constraintSize({ maxHeight: 250 })
          .scrollBar(BarState.Auto);
        }

        // iOS footer (PendingUserInputCard.tsx:380-411): collapse pill, Submit answers, Stop; then Dismiss as text.
        Row({ space: 12 }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.chevron_down'))
              .fontSize(13)
              .fontColor([IosTheme.FOREGROUND_MUTED]);
          }
          .width(40)
          .height(40)
          .backgroundColor(IosTheme.SUBTLE_BG)
          .onClick(() => {
            this.collapsed = true;
          });
          Button(this.localBusy ? 'Submitting…' : 'Submit answers')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .borderRadius(12)
            .backgroundColor(this.canSubmit() ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
            .fontColor(this.canSubmit() ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
            .opacity(this.canSubmit() ? 1 : 0.6)
            .enabled(this.canSubmit())
            .onClick(() => {
              this.submit().catch(() => {});
            });
          if (this.onStop !== null) {
            this.StopPill(40);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        if (this.dismissible()) {
          Button('Dismiss without answering')
            .width('100%')
            .height(36)
            .fontSize(14)
            .backgroundColor(Color.Transparent)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .enabled(!this.localBusy)
            .onClick(() => {
              this.dismiss().catch(() => {});
            });
        }

        if (!this.canOperate) {
          Text('This connection cannot submit answers.')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .width('100%');
        }
      }
      .width('100%')
      .padding(14)
      .borderRadius(18)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .alignItems(HorizontalAlign.Start);
    }
  }
}

/** The card a run shows when it proposes a plan the user must start. */
@Component
export struct ProposedPlanCard {
  @Prop @Watch('onPlanChanged') plan: ProposedPlanView | null = null;
  @Prop implementing: boolean = false;
  @State expanded: boolean = true;
  @State localBusy: boolean = false;
  @State lastPlanId: string = '';
  onImplement: (planId: string) => Promise<void> = async (_planId: string): Promise<void> => {};

  private onPlanChanged(): void {
    const planId: string = this.plan !== null ? this.plan.id : '';
    if (planId !== this.lastPlanId) {
      this.lastPlanId = planId;
      this.localBusy = false;
    }
  }

  private titleText(): string {
    const plan: ProposedPlanView | null = this.plan;
    if (plan === null) {
      return 'Proposed plan';
    }
    const markdown: string = plan.markdown.trim();
    const newlineAt: number = markdown.indexOf('\n');
    const first: string = newlineAt < 0 ? markdown : markdown.substring(0, newlineAt);
    const cleaned: string = first.replace(/^#+\s*/, '').trim();
    return cleaned.length > 0 ? cleaned : 'Proposed plan';
  }

  private summaryText(): string {
    const plan: ProposedPlanView | null = this.plan;
    if (plan === null) {
      return '';
    }
    if (plan.markdown.length > 0) {
      return plan.markdown;
    }
    const lines: string[] = [];
    for (let i: number = 0; i < plan.steps.length; i++) {
      const step: TodoStepView = plan.steps[i];
      lines.push(`${step.status === 'completed' ? '[x]' : '[ ]'} ${step.text}`);
    }
    return lines.join('\n');
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text(this.titleText())
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([IosTheme.FOREGROUND_MUTED])
          .accessibilityLevel('no');
      }
      .width('100%')
      .height(24)
      .onClick(() => {
        this.expanded = !this.expanded;
      });

      if (this.expanded) {
        MarkdownMessageContent({ text: this.summaryText() });
      }

      Row() {
        Button(this.localBusy || this.implementing ? 'Starting…' : 'Implement plan')
          .height(38)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .borderRadius(10)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .opacity(this.localBusy || this.implementing || this.plan === null ? 0.5 : 1)
          .enabled(!this.localBusy && !this.implementing && this.plan !== null)
          .onClick(() => {
            const plan: ProposedPlanView | null = this.plan;
            if (plan === null || this.localBusy || this.implementing) {
              return;
            }
            this.localBusy = true;
            this.onImplement(plan.id).finally(() => {
              this.localBusy = false;
            });
          });
        Blank();
      }
      .width('100%');
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }
}

/** The bar above the composer that shows and manages the queued messages. */
@Component
export struct ThreadQueueBar {
  @Prop @Watch('onRunsChanged') runs: QueuedRunView[] = [];
  @Prop canSteer: boolean = false;
  @Prop paused: boolean = false;
  @Prop @Watch('onBusyChanged') busy: boolean = false;
  @State editingRunId: string = '';
  @State editText: string = '';
  @State localBusyRunId: string = '';
  @State resuming: boolean = false;
  onSteer: (runId: string) => Promise<void> = async (_runId: string): Promise<void> => {};
  onEdit: (runId: string, text: string) => Promise<void> =
    async (_runId: string, _text: string): Promise<void> => {};
  onCancel: (runId: string) => Promise<void> = async (_runId: string): Promise<void> => {};
  onResume: () => Promise<void> = async (): Promise<void> => {};

  private onRunsChanged(): void {
    if (this.editingRunId.length > 0) {
      let found: boolean = false;
      for (let i: number = 0; i < this.runs.length; i++) {
        if (this.runs[i].runId === this.editingRunId) {
          found = true;
          break;
        }
      }
      if (!found) {
        this.editingRunId = '';
        this.editText = '';
      }
    }
  }

  private onBusyChanged(): void {
    if (!this.busy) {
      this.localBusyRunId = '';
      this.resuming = false;
    }
  }

  private isBusy(): boolean {
    return this.busy || this.localBusyRunId.length > 0 || this.resuming;
  }

  private startEdit(run: QueuedRunView): void {
    if (this.isBusy()) {
      return;
    }
    this.editingRunId = run.runId;
    this.editText = run.text;
  }

  private saveEdit(): void {
    if (this.editingRunId.length === 0 || this.editText.trim().length === 0) {
      return;
    }
    const runId: string = this.editingRunId;
    const text: string = this.editText;
    this.localBusyRunId = runId;
    this.editingRunId = '';
    this.editText = '';
    this.onEdit(runId, text).finally(() => {
      this.localBusyRunId = '';
    });
  }

  private steer(run: QueuedRunView): void {
    if (this.isBusy() || !this.canSteer) {
      return;
    }
    this.localBusyRunId = run.runId;
    this.onSteer(run.runId).finally(() => {
      this.localBusyRunId = '';
    });
  }

  private cancel(run: QueuedRunView): void {
    if (this.isBusy()) {
      return;
    }
    this.localBusyRunId = run.runId;
    this.onCancel(run.runId).finally(() => {
      this.localBusyRunId = '';
    });
  }

  private resume(): void {
    if (this.isBusy()) {
      return;
    }
    this.resuming = true;
    this.onResume().finally(() => {
      this.resuming = false;
    });
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        NativeIcon({ name: NativeIcons.CLOCK, glyphSize: 13, color: IosTheme.FOREGROUND_MUTED });
        Text(`Queued · ${this.runs.length}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED);
        Blank();
        if (this.paused) {
          Button(this.resuming ? 'Resuming…' : 'Resume queue')
            .height(28)
            .fontSize(12)
            .borderRadius(8)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .opacity(this.isBusy() ? 0.5 : 1)
            .enabled(!this.isBusy())
            .onClick(() => {
              this.resume();
            });
        }
      }
      .width('100%');

      ForEach(
        this.runs,
        (run: QueuedRunView) => {
          Column({ space: 6 }) {
            if (this.editingRunId === run.runId) {
              TextInput({ text: this.editText })
                .width('100%')
                .height(36)
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND)
                .backgroundColor(IosTheme.CARD_BG)
                .borderRadius(9)
                .border({ width: 1, color: IosTheme.BORDER })
                .padding({ left: 10, right: 10 })
                .enabled(!this.isBusy())
                .onChange((value: string): void => {
                  this.editText = value;
                })
                .onSubmit((): void => {
                  this.saveEdit();
                });
              Row({ space: 8 }) {
                Button('Save')
                  .height(30)
                  .fontSize(12)
                  .borderRadius(8)
                  .backgroundColor(IosTheme.PRIMARY)
                  .fontColor(IosTheme.PRIMARY_FOREGROUND)
                  .enabled(!this.isBusy() && this.editText.trim().length > 0)
                  .onClick(() => {
                    this.saveEdit();
                  });
                Button('Cancel')
                  .height(30)
                  .fontSize(12)
                  .borderRadius(8)
                  .backgroundColor(IosTheme.ROW_HOVER_BG)
                  .fontColor(IosTheme.FOREGROUND)
                  .onClick(() => {
                    this.editingRunId = '';
                    this.editText = '';
                  });
                Blank();
              }
              .width('100%');
            } else {
              Row({ space: 8 }) {
                Text(firstLineText(run.text).length > 0 ? firstLineText(run.text) : 'Queued message')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND)
                  .layoutWeight(1)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });

                if (this.canSteer) {
                  Button('Steer')
                    .height(28)
                    .fontSize(12)
                    .borderRadius(8)
                    .backgroundColor(IosTheme.ROW_HOVER_BG)
                    .fontColor(IosTheme.FOREGROUND)
                    .opacity(this.isBusy() ? 0.5 : 1)
                    .enabled(!this.isBusy())
                    .onClick(() => {
                      this.steer(run);
                    });
                }
                Button('Edit')
                  .height(28)
                  .fontSize(12)
                  .borderRadius(8)
                  .backgroundColor(IosTheme.ROW_HOVER_BG)
                  .fontColor(IosTheme.FOREGROUND)
                  .opacity(this.isBusy() ? 0.5 : 1)
                  .enabled(!this.isBusy())
                  .onClick(() => {
                    this.startEdit(run);
                  });
                Button('Cancel')
                  .height(28)
                  .fontSize(12)
                  .borderRadius(8)
                  .backgroundColor(IosTheme.DANGER_BG)
                  .fontColor(IosTheme.DANGER_FG)
                  .opacity(this.isBusy() ? 0.5 : 1)
                  .enabled(!this.isBusy())
                  .onClick(() => {
                    this.cancel(run);
                  });
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);
            }
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
          .alignItems(HorizontalAlign.Start);
        },
        (run: QueuedRunView): string => run.runId,
      );
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }
}

/** The run's todo list, shown above the composer while the plan is active. */
@Component
export struct TodoStepsCard {
  @Prop steps: TodoStepView[] = [];
  @State expanded: boolean = true;

  private completedCount(): number {
    let count: number = 0;
    for (let i: number = 0; i < this.steps.length; i++) {
      if (this.steps[i].status === 'completed') {
        count += 1;
      }
    }
    return count;
  }

  build() {
    Column({ space: 6 }) {
      if (this.steps.length > 0) {
        Row({ space: 6 }) {
          Text(`Plan · ${this.completedCount()}/${this.steps.length}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          Blank();
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(11)
            .fontColor([IosTheme.FOREGROUND_MUTED])
            .accessibilityLevel('no');
        }
        .width('100%')
        .onClick(() => {
          this.expanded = !this.expanded;
        });

        if (this.expanded) {
          ForEach(
            this.steps,
            (step: TodoStepView) => {
              Row({ space: 8 }) {
                SymbolGlyph(step.status === 'completed'
                  ? $r('sys.symbol.checkmark_circle')
                  : (step.status === 'running' ? $r('sys.symbol.circle_dashed') : $r('sys.symbol.circle')))
                  .fontSize(13)
                  .fontColor([step.status === 'completed' ? IosTheme.EMERALD : IosTheme.FOREGROUND_MUTED])
                  .accessibilityLevel('no');
                Text(step.text)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(step.status === 'completed' ? IosTheme.FOREGROUND_MUTED : IosTheme.FOREGROUND)
                  .layoutWeight(1);
              }
              .width('100%')
              .alignItems(VerticalAlign.Top);
            },
            (step: TodoStepView): string => `${step.id}:${step.status}`,
          );
        }
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }
}
