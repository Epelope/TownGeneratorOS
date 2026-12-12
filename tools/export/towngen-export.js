#!/usr/bin/env node
// Runs the headless town exporter in Node. The generator shares code with the OpenFL web app,
// which expects a browser, so give it the few browser globals it touches before loading.
// Build first: haxe tools/export/build.hxml   (see tools/export/README.md)
global.location = { href: '' };
global.window = global;
global.document = {
  createElement: () => ({
    getContext: () => ({ fillRect() {}, getImageData: () => ({ data: [] }), putImageData() {} }),
  }),
};
const origLog = console.log;
console.log = (...a) => console.error(...a);   // keep Haxe trace() off stdout, which may carry JSON
require('./bin/towngen-core.js');
console.log = origLog;
