import { RpcClient } from '../rpc/RpcClient';
import {
  type FileEntry,
  type ReadFileResult,
  parseListEntriesResult,
  parseReadFileResult,
} from '../net/EnvironmentApi';

const METHOD_LIST_ENTRIES: string = 'projects.listEntries';
const METHOD_SEARCH_ENTRIES: string = 'projects.searchEntries';
const METHOD_READ_FILE: string = 'projects.readFile';
const SEARCH_ENTRIES_LIMIT: number = 200;

export interface DirListing {
  directoryPath: string;
  entries: FileEntry[];
}

interface ListEntriesPayload {
  cwd: string;
  directoryPath?: string;
}

interface SearchEntriesPayload {
  cwd: string;
  query: string;
  limit: number;
}

interface ReadFilePayload {
  cwd: string;
  relativePath: string;
}

export class FilesStore {
  private readonly client: RpcClient;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async listEntries(cwd: string, directoryPath: string): Promise<DirListing> {
    const payload: ListEntriesPayload = { cwd: cwd.trim() };
    const dir: string = directoryPath.trim();
    if (dir.length > 0) {
      payload.directoryPath = dir;
    }
    const raw: object = await this.client.request(METHOD_LIST_ENTRIES, payload);
    return {
      directoryPath: dir,
      entries: parseListEntriesResult(raw, dir),
    };
  }

  async searchEntries(cwd: string, query: string): Promise<DirListing> {
    const trimmedQuery: string = query.trim();
    const payload: SearchEntriesPayload = {
      cwd: cwd.trim(),
      query: trimmedQuery,
      limit: SEARCH_ENTRIES_LIMIT,
    };
    const raw: object = await this.client.request(METHOD_SEARCH_ENTRIES, payload);
    return {
      directoryPath: '',
      entries: parseListEntriesResult(raw, ''),
    };
  }

  async readFile(cwd: string, relativePath: string): Promise<ReadFileResult> {
    const payload: ReadFilePayload = {
      cwd: cwd.trim(),
      relativePath: relativePath,
    };
    const raw: object = await this.client.request(METHOD_READ_FILE, payload);
    return parseReadFileResult(raw);
  }
}
