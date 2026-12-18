import {
  ComponentBuilderContext,
  RNComponentContext,
  RNOHPackage,
  RNViewBase,
} from '@rnoh/react-native-openharmony';

const RNS_SCREEN_CONTENT_WRAPPER_NAME: string = 'RNSScreenContentWrapper';

@Component
struct OriginalPassthroughView {
  public ctx!: RNComponentContext;
  public tag: number = 0;

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      ContentSlot(this.ctx.getContentForTag(this.tag))
    }
  }
}

@Builder
function buildOriginalPassthroughView(ctx: ComponentBuilderContext): void {
  if (ctx.componentName === RNS_SCREEN_CONTENT_WRAPPER_NAME) {
    OriginalPassthroughView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  }
}

export class OriginalPassthroughViewsPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const map: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    map.set(RNS_SCREEN_CONTENT_WRAPPER_NAME, wrapBuilder(buildOriginalPassthroughView));
    return map;
  }
}
