'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

for (const checkout of process.argv.slice(2)) {
    const source = fs.readFileSync(`${checkout}/assets/js/player.js`, 'utf8');
    const start = source.indexOf('videojs.Vhs.xhr.beforeRequest = function(options) {');
    const end = source.indexOf('\n};', start);
    assert.ok(start !== -1 && end !== -1, `Missing player request hook in ${checkout}`);

    const videojs = { Vhs: { xhr: {} } };
    vm.runInNewContext(source.slice(start, end + 3), { videojs });

    const uri = 'https://example.com/companion/videoplayback?host=example';
    const request = { uri, headers: { Range: 'bytes=1487-163356' } };
    const result = videojs.Vhs.xhr.beforeRequest(request);
    assert.equal(result.uri, uri);
    assert.equal(result.headers.Range, 'bytes=1487-163356');

    const withoutRange = { uri };
    assert.equal(videojs.Vhs.xhr.beforeRequest(withoutRange).uri, uri);

    const manifest = { uri: 'https://example.com/manifest', headers: { Range: 'bytes=0-99' } };
    const manifestResult = videojs.Vhs.xhr.beforeRequest(manifest);
    assert.equal(manifestResult.uri, 'https://example.com/manifest?local=true');
    assert.equal(manifestResult.headers.Range, 'bytes=0-99');
}
