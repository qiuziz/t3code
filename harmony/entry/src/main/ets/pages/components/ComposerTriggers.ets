/**
 * Mirrors packages/shared/src/composerTrigger.ts for /clear and /side|/btw.
 * Kept local so ArkTS does not import the TS package tree.
 */

export function isClearComposerCommand(text: string): boolean {
  return /^\/clear\s*$/i.test(text.trim());
}

/** Returns the prompt after /side|/btw, or null when the text is not that command. */
export function parseSideChatCommand(text: string): string | null {
  const match: RegExpMatchArray | null = text.trim().match(/^\/(?:side|btw)(?:\s+([\s\S]*))?$/i);
  if (match === null) {
    return null;
  }
  const prompt: string = match[1] !== undefined ? match[1].trim() : '';
  return prompt;
}
