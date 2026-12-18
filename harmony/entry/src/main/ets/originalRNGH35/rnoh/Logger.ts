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
import { RNOHContext } from '@rnoh/react-native-openharmony/ts';

export type RNGHLoggerMessage = string | Object;

export interface RNGHLogger {
  cloneAndJoinPrefix(prefix: string): RNGHLogger;

  debug(msg: RNGHLoggerMessage);

  info(msg: string): void;

  warn(warn: string);

  error(msg: string);
}

export class DevelopmentRNGHLogger implements RNGHLogger {
  constructor(
    protected rnohLogger: RNOHContext['logger'],
    protected prefix: string
  ) {}

  error(msg: string) {
    this.log('error', msg);
  }

  warn(msg: string) {
    this.log('warn', msg);
  }

  info(msg: string) {
    this.log('info', msg);
  }

  debug(msg: RNGHLoggerMessage) {
    this.log('debug', typeof msg === 'string' ? msg : JSON.stringify(msg));
  }

  protected log(type: 'debug' | 'info' | 'warn' | 'error', msg: string) {
    this.rnohLogger[type](`${this.prefix}: ${this.stringifyMsg(msg)}`);
  }

  private stringifyMsg(msg: RNGHLoggerMessage): string {
    if (typeof msg === 'string') {
      return msg;
    } else {
      return JSON.stringify(msg);
    }
  }

  cloneAndJoinPrefix(prefix: string) {
    return new DevelopmentRNGHLogger(
      this.rnohLogger,
      `${this.prefix}::${prefix}`
    );
  }
}

export class ProductionRNGHLogger extends DevelopmentRNGHLogger {
  override debug(msg: string) {
    // NOOP
  }

  override cloneAndJoinPrefix(prefix: string) {
    return new ProductionRNGHLogger(
      this.rnohLogger,
      `${this.prefix}::${prefix}`
    );
  }
}
