/**
 * MIT License
 *
 * Copyright (C) 2025 Huawei Device Co., Ltd.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */
import {
  TurboModule,
  TurboModuleContext,
} from '@rnoh/react-native-openharmony/ts';
import { TM } from '../generated/ts';
import {
  DevelopmentRNGHLogger,
  ProductionRNGHLogger,
  RNGHLogger,
} from './Logger';

export enum ActionType {
  REANIMATED_WORKLET = 1,
  NATIVE_ANIMATED_EVENT = 2,
  JS_FUNCTION_OLD_API = 3,
  JS_FUNCTION_NEW_API = 4,
}

/** RNGH handler states, as the JS side and cpp/native/GestureConfig.h number them. */
export enum State {
  UNDETERMINED,
  FAILED,
  BEGAN,
  CANCELLED,
  ACTIVE,
  END,
}

interface NativeHandler {
  handlerName: string;
  config: Readonly<Record<string, unknown>>;
  relations?: NativeRelations;
}

interface NativeRelations {
  waitFor: number[];
  simultaneousHandlers: number[];
  blocksHandlers: number[];
}

interface NativeRelationsInput {
  waitFor?: unknown;
  simultaneousHandlers?: unknown;
  blocksHandlers?: unknown;
}

function copyRelationTags(value: unknown): number[] | undefined {
  if (value === undefined || value === null) {
    return [];
  }
  if (!Array.isArray(value)) {
    return undefined;
  }
  const result: number[] = [];
  for (const tag of value) {
    if (typeof tag !== 'number' || !Number.isInteger(tag) ||
        tag < 1 || tag > 2147483647) {
      return undefined;
    }
    result.push(tag);
  }
  return result;
}

// RNGH 3.5 sends hitSlop as a number or six nullable slots (L,T,R,B,W,H).
// The existing CPF C++ recognizers read a number or keyed object.
function nativeConfig(input: Object): Readonly<Record<string, unknown>> | undefined {
  if (input === null || typeof input !== 'object' || Array.isArray(input)) {
    return undefined;
  }
  const source = input as Readonly<Record<string, unknown>>;
  const result: Record<string, unknown> = {};
  for (const key of Object.keys(source)) {
    if (key === '__proto__' || key === 'constructor' || key === 'prototype') {
      continue;
    }
    const value = source[key];
    if (value === undefined) {
      continue;
    }
    if (key === 'hitSlop' && Array.isArray(value)) {
      const edges: string[] = ['left', 'top', 'right', 'bottom', 'width', 'height'];
      if (value.length !== edges.length) {
        return undefined;
      }
      const slop: Record<string, number> = {};
      for (let i = 0; i < edges.length; i += 1) {
        const slot: unknown = value[i];
        if (slot === null || slot === undefined) {
          continue;
        }
        if (typeof slot !== 'number' || !Number.isFinite(slot)) {
          return undefined;
        }
        slop[edges[i]] = slot;
      }
      result[key] = slop;
    } else {
      result[key] = value;
    }
  }
  return result;
}

function wireConfig(handler: NativeHandler): Readonly<Record<string, unknown>> {
  if (handler.relations === undefined) {
    return handler.config;
  }
  return Object.assign({}, handler.config, handler.relations);
}

/**
 * The ArkTS half of the turbo module: it keeps each handler's config until the
 * attach brings the actionType, then drives cpp/NativeGestureManager with the
 * RNGH::NATIVE_GH_* messages. Recognition and emission happen entirely in C++.
 */
export class RNGestureHandlerModule
  extends TurboModule
  implements TM.RNGestureHandlerModule.Spec
{
  static readonly NAME = 'RNGestureHandlerModule';

  /** Handlers cpp/NativeGestureManager implements. */
  private static readonly NATIVE_HANDLER_NAMES = new Set<string>([
    'TapGestureHandler',
    'LongPressGestureHandler',
    'PanGestureHandler',
    'PinchGestureHandler',
    'RotationGestureHandler',
    'FlingGestureHandler',
    'NativeViewGestureHandler',
    'ManualGestureHandler',
    'ForceTouchGestureHandler',
  ]);

  /** Config keys with no native counterpart; attached anyway, with a warning. */
  private static readonly NATIVE_IGNORED_CONFIG_KEYS = [
    'enableTrackpadTwoFingerGesture',
  ];

  private logger: RNGHLogger;
  private handlerByTag = new Map<number, NativeHandler>();
  private disposed: boolean = false;
  private attachmentByTag = new Map<
    number,
    { viewTag: number; actionType: ActionType }
  >();
  /** Handler kinds already reported as unsupported, so each is warned about once. */
  private reportedUnsupportedHandlerNames = new Set<string>();

  constructor(ctx: TurboModuleContext, isDevModeEnabled: boolean = false) {
    super(ctx);
    const rootLogger: RNGHLogger =
      isDevModeEnabled && ctx.isDebugModeEnabled
        ? new DevelopmentRNGHLogger(ctx.logger, 'RNGH')
        : new ProductionRNGHLogger(ctx.logger, 'RNGH');
    this.logger = rootLogger.cloneAndJoinPrefix('RNGestureHandlerModule');
  }

  public install() {
    return true;
  }

  public createGestureHandler(
    handlerName: string,
    handlerTag: number,
    config: Readonly<Record<string, unknown>>
  ) {
    if (this.disposed) {
      return;
    }
    const logger = this.logger.cloneAndJoinPrefix('createGestureHandler');
    logger.debug({ handlerName, handlerTag, config });
    if (!RNGestureHandlerModule.NATIVE_HANDLER_NAMES.has(handlerName)) {
      if (!this.reportedUnsupportedHandlerNames.has(handlerName)) {
        this.reportedUnsupportedHandlerNames.add(handlerName);
        logger.warn(
          `RNGH: ${handlerName} has no implementation; handlers of this kind are ignored`
        );
      }
      return;
    }
    const normalized = nativeConfig(config);
    if (normalized === undefined) {
      return;
    }
    this.warnAboutIgnoredConfig(handlerName, handlerTag, normalized);
    // sent to C++ at attach, which brings the actionType
    const handler: NativeHandler = { handlerName, config: normalized };
    this.handlerByTag.set(handlerTag, handler);
    this.publishOriginalNativeDefinition(handlerTag, handler);
  }

  public attachGestureHandler(
    handlerTag: number,
    viewTag: number,
    actionType: ActionType
  ) {
    const handler = this.handlerByTag.get(handlerTag);
    if (handler === undefined) {
      return;
    }
    // emission channel per actionType: see NativeGestureManager::emitEvent
    this.logger
      .cloneAndJoinPrefix('attachGestureHandler')
      .debug(
        `attaching ${handler.handlerName} ${handlerTag} to view ${viewTag}`
      );
    this.ctx.rnInstance.postMessageToCpp('RNGH::NATIVE_GH_ATTACH', {
      handlerTag,
      viewTag,
      actionType,
      handlerName: handler.handlerName,
      config: wireConfig(handler),
    });
    this.attachmentByTag.set(handlerTag, { viewTag, actionType });
  }

  // RNGH 3.5 primitive: replace all three relation lists independently of recognizer config.
  // The per-RNInstance handler exists before native attach, so the first attach carries it too.
  public configureRelations(handlerTag: number, relations: Object): void {
    const handler = this.handlerByTag.get(handlerTag);
    if (handler === undefined || relations === null || typeof relations !== 'object' ||
        Array.isArray(relations) || !Number.isInteger(handlerTag) ||
        handlerTag < 1 || handlerTag > 2147483647) {
      return;
    }
    const input = relations as NativeRelationsInput;
    const waitFor = copyRelationTags(input.waitFor);
    const simultaneousHandlers = copyRelationTags(input.simultaneousHandlers);
    const blocksHandlers = copyRelationTags(input.blocksHandlers);
    if (waitFor === undefined || simultaneousHandlers === undefined || blocksHandlers === undefined) {
      return;
    }
    const next: NativeRelations = { waitFor, simultaneousHandlers, blocksHandlers };
    handler.relations = next;
    this.publishOriginalNativeDefinition(handlerTag, handler);
    if (this.attachmentByTag.has(handlerTag)) {
      this.ctx.rnInstance.postMessageToCpp('RNGH::NATIVE_GH_CONFIGURE_RELATIONS', {
        handlerTag,
        relations: next,
      });
    }
  }

  // 3.5 set replaces the explicit config, allowing the native recognizer's
  // defaults to take over omitted properties. It does not reset v3 relations.
  public setGestureHandlerConfig(handlerTag: number, newConfig: Object): void {
    this.applyNativeConfiguration(handlerTag, newConfig, true);
  }

  // 3.5 worklet updates are sparse. Only present properties replace values,
  // and a normalized hitSlop is a complete value (never a deep merge).
  public updateGestureHandlerConfig(handlerTag: number, newConfig: Object): void {
    this.applyNativeConfiguration(handlerTag, newConfig, false);
  }

  // Keep the previously exported 2.x method's full-replace semantics.
  public updateGestureHandler(
    handlerTag: number,
    newConfig: Readonly<Record<string, unknown>>
  ): void {
    this.applyNativeConfiguration(handlerTag, newConfig, true);
  }

  private applyNativeConfiguration(handlerTag: number, input: Object, replace: boolean): void {
    const handler = this.handlerByTag.get(handlerTag);
    if (handler === undefined) {
      return;
    }
    const sanitized = nativeConfig(input);
    if (sanitized === undefined) {
      return;
    }
    const newConfig = replace ? sanitized : Object.assign({}, handler.config, sanitized);
    const isUnchanged = JSON.stringify(handler.config) === JSON.stringify(newConfig);
    const next: NativeHandler = {
      handlerName: handler.handlerName,
      config: newConfig,
      relations: handler.relations,
    };
    this.handlerByTag.set(handlerTag, next);
    if (isUnchanged) {
      return;
    }
    this.warnAboutIgnoredConfig(handler.handlerName, handlerTag, newConfig);
    this.publishOriginalNativeDefinition(handlerTag, next);
    if (this.attachmentByTag.has(handlerTag)) {
      this.ctx.rnInstance.postMessageToCpp('RNGH::NATIVE_GH_UPDATE', {
        handlerTag,
        config: wireConfig(next),
      });
    }
  }

  private publishOriginalNativeDefinition(handlerTag: number, handler: NativeHandler): void {
    if (handler.handlerName === 'NativeViewGestureHandler') {
      this.ctx.rnInstance.postMessageToCpp('RNGH::V3_NATIVE_DEFINITION', {
        handlerTag,
        config: wireConfig(handler),
      });
    }
  }

  public dropGestureHandler(handlerTag: number) {
    const handler = this.handlerByTag.get(handlerTag);
    this.handlerByTag.delete(handlerTag);
    if (handler?.handlerName === 'NativeViewGestureHandler') {
      this.ctx.rnInstance.postMessageToCpp('RNGH::V3_NATIVE_DEFINITION_DROP', { handlerTag });
    }
    if (this.attachmentByTag.delete(handlerTag)) {
      this.ctx.rnInstance.postMessageToCpp('RNGH::NATIVE_GH_DROP', {
        handlerTag,
      });
    }
  }

  public override __onDestroy__(): void {
    this.disposed = true;
    this.handlerByTag.clear();
    this.attachmentByTag.clear();
    super.__onDestroy__();
  }

  public handleSetJSResponder(tag: number, blockNativeResponder: boolean) {
    this.logger
      .cloneAndJoinPrefix('handleSetJSResponder')
      .warn('not implemented');
  }

  public handleClearJSResponder() {
    this.logger
      .cloneAndJoinPrefix('handleClearJSResponder')
      .warn('not implemented');
  }

  public flushOperations() {
    // no-op
  }

  /**
   * The StateManager path (Gesture.Manual and manualActivation): reanimated's
   * setGestureState lands here through its own turbo module.
   */
  public setGestureHandlerState(handlerTag: number, newState: State) {
    if (!this.handlerByTag.has(handlerTag)) {
      return;
    }
    this.ctx.rnInstance.postMessageToCpp('RNGH::NATIVE_GH_SET_STATE', {
      handlerTag,
      state: newState,
    });
  }

  private warnAboutIgnoredConfig(
    handlerName: string,
    handlerTag: number,
    config: Readonly<Record<string, unknown>>
  ) {
    const ignored = RNGestureHandlerModule.NATIVE_IGNORED_CONFIG_KEYS.filter(
      (key) => config[key] != null
    );
    if (ignored.length > 0) {
      this.logger.warn(
        `RNGH: ${handlerName} ${handlerTag} uses config the native pipeline ignores: ${ignored.join(', ')}`
      );
    }
  }
}
