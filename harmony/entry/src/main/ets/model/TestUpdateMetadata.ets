const MAX_PAGE_LENGTH: number = 65536;

export interface TestUpdateMetadata {
  versionName: string;
  versionCode: number;
  canUpdate: boolean;
}

export function readTestUpdateMetadata(page: string, installedCode: number): TestUpdateMetadata | null {
  if (page.length === 0 || page.length > MAX_PAGE_LENGTH ||
    !Number.isSafeInteger(installedCode) || installedCode <= 0) {
    return null;
  }
  // Only accept a single release pair in the landing page head; body copy or history is not metadata.
  const start: number = page.indexOf('<head>');
  const end: number = page.indexOf('</head>');
  if (start < 0 || end <= start) {
    return null;
  }
  const head: string = page.substring(start + 6, end);
  const nameTag: RegExp = /<meta\s+name="t3-version"\s+content="([0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5})"\s*\/?>/g;
  const codeTag: RegExp = /<meta\s+name="t3-version-code"\s+content="([1-9][0-9]{0,9})"\s*\/?>/g;
  const name = nameTag.exec(head);
  const code = codeTag.exec(head);
  if (name === null || code === null || nameTag.exec(head) !== null || codeTag.exec(head) !== null) {
    return null;
  }
  const versionCode: number = Number(code[1]);
  if (!Number.isSafeInteger(versionCode)) {
    return null;
  }
  return { versionName: name[1], versionCode: versionCode, canUpdate: versionCode > installedCode };
}

