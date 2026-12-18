import { fileIo as fs } from '@kit.CoreFileKit';

/** Checkpoint the same existing native cache format before a real process restart. */
export function writeExactRendererCheckpoint(destination: string, text: string): boolean {
  const scratch: string = destination + '.renderer-checkpoint.tmp';
  let file: fs.File | null = null;
  try {
    file = fs.openSync(scratch, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, text);
    fs.fsyncSync(file.fd);
    fs.closeSync(file.fd);
    file = null;
    if (fs.readTextSync(scratch) !== text) { return false; }
    fs.renameSync(scratch, destination);
    return fs.readTextSync(destination) === text;
  } catch (_caught) {
    return false;
  } finally {
    if (file !== null) { try { fs.closeSync(file.fd); } catch (_caught) {} }
    try {
      if (fs.accessSync(scratch)) { fs.unlinkSync(scratch); }
    } catch (_caught) {}
  }
}
