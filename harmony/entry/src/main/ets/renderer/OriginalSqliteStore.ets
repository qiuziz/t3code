import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const SAFE_DB_NAME_RE: RegExp = /^[A-Za-z0-9._-]{1,80}$/;
const SINGLE_QUOTE: string = String.fromCharCode(39);

interface SqliteOkResponse {
  ok: boolean;
  name?: string;
  changes?: number;
  lastInsertRowId?: number;
  rows?: Array<Record<string, Object | null>>;
  error?: string;
}

function encodeOk(res: SqliteOkResponse): string {
  return JSON.stringify(res);
}

function encodeErr(err: Object | string | number | boolean | null | undefined): string {
  let msg: string = 'unknown-sqlite-error';
  if (typeof err === 'string') {
    msg = err;
  } else if (err instanceof Error) {
    msg = err.message;
  } else if (err !== null && err !== undefined) {
    msg = String(err);
  }
  const res: SqliteOkResponse = { ok: false, error: msg };
  return JSON.stringify(res);
}

function splitSqlStatements(sql: string): string[] {
  const statements: string[] = [];
  let current: string = '';
  let inSingleQuote: boolean = false;
  let inDoubleQuote: boolean = false;
  let inLineComment: boolean = false;
  let inBlockComment: boolean = false;

  for (let i = 0; i < sql.length; i++) {
    const ch: string = sql[i];
    const next: string = i + 1 < sql.length ? sql[i + 1] : '';

    if (inLineComment) {
      if (ch === '\n') {
        inLineComment = false;
        current += ch;
      }
      continue;
    }
    if (inBlockComment) {
      if (ch === '*' && next === '/') {
        inBlockComment = false;
        i++;
      }
      continue;
    }
    if (!inSingleQuote && !inDoubleQuote) {
      if (ch === '-' && next === '-') {
        inLineComment = true;
        i++;
        continue;
      }
      if (ch === '/' && next === '*') {
        inBlockComment = true;
        i++;
        continue;
      }
    }
    if (ch === SINGLE_QUOTE && !inDoubleQuote) {
      if (inSingleQuote && next === SINGLE_QUOTE) {
        current += SINGLE_QUOTE + SINGLE_QUOTE;
        i++;
        continue;
      }
      inSingleQuote = !inSingleQuote;
      current += ch;
      continue;
    }
    if (ch === '"' && !inSingleQuote) {
      inDoubleQuote = !inDoubleQuote;
      current += ch;
      continue;
    }
    if (ch === ';' && !inSingleQuote && !inDoubleQuote) {
      const trimmed: string = current.trim();
      if (trimmed.length > 0) {
        statements.push(trimmed);
      }
      current = '';
      continue;
    }
    current += ch;
  }

  const tail: string = current.trim();
  if (tail.length > 0) {
    statements.push(tail);
  }
  return statements;
}

function parseBindArgs(paramsJson: string): Array<relationalStore.ValueType> {
  if (!paramsJson || paramsJson === '[]') {
    return [];
  }
  const raw: Object = JSON.parse(paramsJson) as Object;
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: Array<relationalStore.ValueType> = [];
  for (let i = 0; i < raw.length; i++) {
    const item: Object | null | undefined = raw[i] as Object | null | undefined;
    if (item === null || item === undefined) {
      out.push(null);
    } else if (typeof item === 'string' || typeof item === 'number' || typeof item === 'boolean') {
      out.push(item as relationalStore.ValueType);
    } else {
      out.push(JSON.stringify(item));
    }
  }
  return out;
}

/**
 * 1:1 HarmonyOS native relationalStore (SQLite 3) backing for official iOS RN expo-sqlite.
 */
export class OriginalSqliteStore {
  private readonly context: common.UIAbilityContext;
  private readonly stores: Map<string, relationalStore.RdbStore> = new Map<string, relationalStore.RdbStore>();

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  private normalizeName(name: string): string {
    const base: string = name.trim();
    if (!SAFE_DB_NAME_RE.test(base)) {
      throw new Error('invalid-db-name');
    }
    return base;
  }

  private async ensureStore(name: string): Promise<relationalStore.RdbStore> {
    const key: string = this.normalizeName(name);
    const existing: relationalStore.RdbStore | undefined = this.stores.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const config: relationalStore.StoreConfig = {
      name: key,
      securityLevel: relationalStore.SecurityLevel.S1,
    };
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(this.context, config);
    this.stores.set(key, store);
    return store;
  }

  async open(name: string): Promise<string> {
    try {
      const key: string = this.normalizeName(name);
      await this.ensureStore(key);
      return encodeOk({ ok: true, name: key });
    } catch (err) {
      return encodeErr(err as Object);
    }
  }

  async exec(name: string, sql: string): Promise<string> {
    try {
      const store: relationalStore.RdbStore = await this.ensureStore(name);
      const statements: string[] = splitSqlStatements(sql);
      for (let i = 0; i < statements.length; i++) {
        const stmt: string = statements[i];
        try {
          await store.executeSql(stmt);
        } catch (stmtErr) {
          if (/^PRAGMA\s+journal_mode\b/i.test(stmt)) {
            continue;
          }
          throw stmtErr as Error;
        }
      }
      return encodeOk({ ok: true });
    } catch (err) {
      return encodeErr(err as Object);
    }
  }

  async run(name: string, sql: string, paramsJson: string): Promise<string> {
    try {
      const store: relationalStore.RdbStore = await this.ensureStore(name);
      const bindArgs: Array<relationalStore.ValueType> = parseBindArgs(paramsJson);
      await store.executeSql(sql, bindArgs);
      return encodeOk({ ok: true, changes: 0, lastInsertRowId: 0 });
    } catch (err) {
      return encodeErr(err as Object);
    }
  }

  async query(name: string, sql: string, paramsJson: string): Promise<string> {
    let rs: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = await this.ensureStore(name);
      const bindArgs: Array<relationalStore.ValueType> = parseBindArgs(paramsJson);
      rs = await store.querySql(sql, bindArgs);
      const columns: string[] = rs.columnNames;
      const rows: Array<Record<string, Object | null>> = [];
      while (rs.goToNextRow()) {
        const row: Record<string, Object | null> = {};
        for (let i = 0; i < columns.length; i++) {
          const colName: string = columns[i];
          const val: relationalStore.ValueType = rs.getValue(i);
          if (val === null || val === undefined) {
            row[colName] = null;
          } else if (val instanceof Uint8Array) {
            row[colName] = Array.from(val);
          } else {
            row[colName] = val as Object;
          }
        }
        rows.push(row);
      }
      return encodeOk({ ok: true, rows });
    } catch (err) {
      return encodeErr(err as Object);
    } finally {
      if (rs !== null) {
        try {
          rs.close();
        } catch {
          // ignore close error
        }
      }
    }
  }

  async transaction(name: string, op: string): Promise<string> {
    try {
      const store: relationalStore.RdbStore = await this.ensureStore(name);
      if (op === 'begin') {
        store.beginTransaction();
      } else if (op === 'commit') {
        store.commit();
      } else if (op === 'rollback') {
        store.rollBack();
      } else {
        throw new Error('unsupported-transaction-op');
      }
      return encodeOk({ ok: true });
    } catch (err) {
      return encodeErr(err as Object);
    }
  }

  async close(name: string): Promise<string> {
    try {
      const key: string = this.normalizeName(name);
      const store: relationalStore.RdbStore | undefined = this.stores.get(key);
      if (store !== undefined) {
        this.stores.delete(key);
        await store.close();
      }
      return encodeOk({ ok: true });
    } catch (err) {
      return encodeErr(err as Object);
    }
  }

  closeAll(): void {
    const values: Array<relationalStore.RdbStore> = Array.from(this.stores.values());
    this.stores.clear();
    for (let i = 0; i < values.length; i++) {
      try {
        void values[i].close();
      } catch {
        // ignore close error on teardown
      }
    }
  }
}
