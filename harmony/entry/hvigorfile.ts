import { hapTasks } from '@ohos/hvigor-ohos-plugin';
import { HvigorNode, HvigorPlugin } from '@ohos/hvigor';
import * as fs from 'fs';
import * as path from 'path';

function removeProfdataUnder(dir: string): void {
  if (!fs.existsSync(dir)) {
    return;
  }
  const stack: string[] = [dir];
  while (stack.length > 0) {
    const current = stack.pop()!;
    let entries: fs.Dirent[];
    try {
      entries = fs.readdirSync(current, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      const fullPath = path.join(current, entry.name);
      if (entry.isDirectory()) {
        stack.push(fullPath);
      } else if (entry.name === 'rnoh.profdata') {
        try {
          fs.unlinkSync(fullPath);
        } catch {
          // Best-effort cleanup of PGO profile artifact shipped inside RNOH HAR.
        }
      }
    }
  }
}

function stripRnohProfdataPlugin(): HvigorPlugin {
  return {
    pluginId: 't3StripRnohProfdata',
    apply(node: HvigorNode): void {
      const entryDir = node.getNodePath();
      const harmonyRoot = path.dirname(entryDir);
      // Remove from unpacked oh_modules rawfile before ProcessResource copies it into HAP.
      removeProfdataUnder(path.join(harmonyRoot, 'oh_modules'));
      removeProfdataUnder(path.join(entryDir, 'oh_modules'));
      removeProfdataUnder(path.join(entryDir, 'build'));
    }
  };
}

export default {
  system: hapTasks,
  plugins: [stripRnohProfdataPlugin()]
};
