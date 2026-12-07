import { pdfService, pdfViewManager, PdfView } from '@kit.PDFKit';
import { IosTheme } from './IosTheme';
import { PdfPreviewDownload, pdfDownloadErrorText, sweepStalePdfPreviewCacheOnce } from './PdfPreviewDownload';

const PDF_SERVICE_SYSCAP: string = 'SystemCapability.OfficeService.PDFService.Core';
const PHASE_LOADING: string = 'loading';
const PHASE_READY: string = 'ready';
const PHASE_ERROR: string = 'error';

/** PDFKit reports parse failures by enum; the page only needs a short, safe reason. */
export function pdfParseErrorText(result: pdfService.ParseResult): string {
  if (result === pdfService.ParseResult.PARSE_ERROR_PASSWORD) {
    return 'This PDF is password protected.';
  }
  if (result === pdfService.ParseResult.PARSE_ERROR_FORMAT) {
    return 'This file is not a valid PDF.';
  }
  return 'The PDF could not be opened on this device.';
}

/**
 * One workspace PDF in the Files preview, rendered by the native `PdfView` (PDF Kit,
 * API 12+). The component needs a local path, so the signed, same-origin URL is streamed
 * into one app-cache file with a byte cap; the transfer refuses redirects, checks the
 * response and `%PDF-` header, and deletes the file when the preview leaves or fails.
 * The URL is never logged and is sent without an Authorization header.
 */
@Component
export struct ThreadFilePdfPreview {
  @Prop @Watch('onUriChanged') uri: string = '';
  /** Re-mints the URL; a new `uri` clears the failure and reloads. */
  onRetry: () => void = (): void => {};

  @State phase: string = PHASE_LOADING;
  @State errorText: string = '';
  @State pdfSupported: boolean = true;

  private readonly controller: pdfViewManager.PdfController = new pdfViewManager.PdfController();
  private download: PdfPreviewDownload | null = null;
  private disposed: boolean = false;
  /** Bumped on every load and teardown; a stale download or parse result is dropped. */
  private loadToken: number = 0;

  aboutToAppear(): void {
    this.disposed = false;
    this.pdfSupported = canIUse(PDF_SERVICE_SYSCAP);
    this.sweepStaleCache();
    if (this.uri.length > 0) {
      this.start();
    }
  }

  /**
   * Clears the preview copies a killed download left in the app cache. It runs once per
   * process, so a long-lived app never repeats it, and a failed sweep never blocks a preview.
   */
  private sweepStaleCache(): void {
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        return;
      }
      sweepStalePdfPreviewCacheOnce(host.cacheDir, Date.now());
    } catch (_caught) {
      // Housekeeping is best-effort; the preview itself must still open.
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.loadToken++;
    this.releaseDocument();
    this.releaseDownload();
  }

  onUriChanged(): void {
    this.releaseDocument();
    this.releaseDownload();
    if (!this.disposed && this.uri.length > 0) {
      this.start();
    }
  }

  private async start(): Promise<void> {
    if (!this.pdfSupported) {
      this.failWithText('PDF preview is not available on this device.');
      return;
    }
    const uri: string = this.uri;
    const token: number = ++this.loadToken;
    this.releaseDocument();
    this.releaseDownload();
    this.phase = PHASE_LOADING;
    this.errorText = '';
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.failWithText('This PDF could not be prepared on this device.');
      return;
    }
    const download: PdfPreviewDownload = new PdfPreviewDownload(host.cacheDir);
    this.download = download;
    let path: string;
    try {
      path = await download.download(uri);
    } catch (caught) {
      this.disposeDownload(download);
      if (token !== this.loadToken || this.disposed) {
        return;
      }
      this.fail(caught as Object);
      return;
    }
    if (token !== this.loadToken || this.disposed) {
      this.disposeDownload(download);
      return;
    }
    let result: pdfService.ParseResult;
    try {
      result = await this.controller.loadDocument(path);
    } catch (_caught) {
      this.releaseDocument();
      this.disposeDownload(download);
      if (token !== this.loadToken || this.disposed) {
        return;
      }
      this.failWithText('The PDF could not be opened on this device.');
      return;
    }
    if (token !== this.loadToken || this.disposed) {
      this.releaseDocument();
      this.disposeDownload(download);
      return;
    }
    if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
      this.releaseDocument();
      this.disposeDownload(download);
      this.failWithText(pdfParseErrorText(result));
      return;
    }
    this.phase = PHASE_READY;
  }

  private releaseDocument(): void {
    try {
      this.controller.releaseDocument();
    } catch (_caught) {
      // Releasing an unloaded controller or a failed parse is allowed to fail.
    }
  }

  /** Detaches and deletes one attempt's file, but only if it is still the current attempt. */
  private disposeDownload(download: PdfPreviewDownload): void {
    if (this.download === download) {
      this.download = null;
    }
    download.dispose();
  }

  private releaseDownload(): void {
    const current: PdfPreviewDownload | null = this.download;
    this.download = null;
    if (current !== null) {
      current.dispose();
    }
  }

  private fail(caught: Object): void {
    const message: string = caught instanceof Error ? caught.message : '';
    this.failWithText(pdfDownloadErrorText(message));
  }

  private failWithText(text: string): void {
    this.phase = PHASE_ERROR;
    this.errorText = text;
  }

  build() {
    Stack() {
      if (this.pdfSupported) {
        PdfView({
          controller: this.controller,
          pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
          // iOS renders the whole document as one scrolling page; keep that continuity.
          isContinuous: true,
          showScroll: true,
          pageFit: pdfService.PageFit.FIT_WIDTH,
        })
          .width('100%')
          .height('100%');
      }
      if (this.phase === PHASE_LOADING) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(26)
            .height(26)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Preparing PDF...')
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(IosTheme.SCREEN_BG);
      } else if (this.phase === PHASE_ERROR) {
        Column({ space: 10 }) {
          Text('PDF unavailable')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.DANGER_FG);
          Text(this.errorText)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center)
            .copyOption(CopyOptions.LocalDevice);
          Button('Try again')
            .height(34)
            .fontSize(13)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick(() => {
              this.onRetry();
            });
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(24)
        .backgroundColor(IosTheme.SCREEN_BG);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
