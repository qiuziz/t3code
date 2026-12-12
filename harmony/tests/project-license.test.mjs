import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const load = (path) => readFileSync(new URL(path, import.meta.url));
const source = load('../entry/src/main/ets/pages/components/ProjectLicenseView.ets').toString();
const settings = load('../entry/src/main/ets/pages/SettingsView.ets').toString();

test('About navigates to a native project license and Back returns to About', () => {
  const about = settings.slice(settings.indexOf('private AboutBody()'));
  assert.match(about, /title: [^\n]*'Open source license',\s*onTap: \(\): void => \{ this.page = 'project-license'; \}/);
  assert.match(settings, /else if \(this.page === 'project-license'\) \{\s*ProjectLicenseView\(/);
  const back = settings.slice(settings.indexOf('private handleInnerBack()'));
  assert.match(back, /if \(this.page === 'project-license'\) \{\s*this.page = 'about';\s*return true;/);
});

test('the native text is decoded from byte-identical packaged project LICENSE, with no network fallback', () => {
  const named = /PROJECT_LICENSE_RESOURCE: string = '([a-z0-9_]+\.txt)'/.exec(source);
  assert.ok(named);
  assert.deepEqual(load('../entry/src/main/resources/rawfile/' + named[1]), load('../../LICENSE'));
  assert.match(source, /getRawFileContentSync\(PROJECT_LICENSE_RESOURCE\)/);
  assert.match(source, /Text\(this.license.length > 0 \? this.license/);
  assert.match(source, /The bundled license could not be read\./);
  assert.doesNotMatch(source, /https?:|@kit\.NetworkKit|\bWeb\(|openLink\(/);
});
