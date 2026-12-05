const PART_PREFIX: string = '\u001e';

export function isFramePartPrefix(text: string): boolean {
  return text.startsWith(PART_PREFIX);
}

/** Matches joinSocketFrameParts: drop each leading record separator and concatenate. */
export function assembleFrameParts(parts: string[]): string {
  let assembled: string = '';
  for (let index: number = 0; index < parts.length; index++) {
    const part: string = parts[index];
    if (isFramePartPrefix(part)) {
      assembled += part.slice(PART_PREFIX.length);
    } else {
      assembled += part;
    }
  }
  return assembled;
}

