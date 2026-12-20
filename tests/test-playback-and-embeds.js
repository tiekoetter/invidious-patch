'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

for (const checkout of process.argv.slice(2)) {
    const read = path => fs.readFileSync(`${checkout}/${path}`, 'utf8');

    for (const route of ['watch', 'embed', 'api/manifest', 'video_playback']) {
        const source = read(`src/invidious/routes/${route}.cr`);
        assert.match(source, /invidious_companion = BackendInfo\.current_companion\(env\)/, route);
        assert.doesNotMatch(source, /CONFIG\.invidious_companion\.sample/, route);
    }

    const download = read('src/invidious/frontend/watch_page.cr');
    assert.match(download, /if invidious_companion\s+url = "#\{invidious_companion\.public_url\}\/download/);
    assert.doesNotMatch(download, /CONFIG\.invidious_companion\.sample/);

    const watch = read('src/invidious/views/watch.ecr');
    assert.match(watch, /download_widget\(locale, video, video_assets, invidious_companion\)/);
    assert.doesNotMatch(watch, /link-iv-embed|og:video:url|og:video:secure_url|twitter:player/);
    assert.match(watch, /twitter:card" content="summary_large_image"/);

    const routes = read('src/invidious/routing.cr');
    assert.doesNotMatch(routes, /get "\/embed(?:\/|:)/);
    const beforeAll = read('src/invidious/routes/before_all.cr');
    assert.match(beforeAll, /"frame-ancestors 'none'"/);
    assert.doesNotMatch(beforeAll, /frame_ancestors =/);
    const handlers = read('src/invidious/helpers/handlers.cr');
    assert.doesNotMatch(handlers, /exclude \["\/embed\/\*"\]/);
    const comments = read('src/invidious/frontend/comments_youtube.cr');
    assert.doesNotMatch(comments, /<iframe[^>]+\/embed\//);
    assert.match(comments, /href="\/watch\?v=#\{URI\.encode_www_form\(video_id\)\}"/);

    const player = read('assets/js/player.js');
    const start = player.indexOf('var shareOptions = {');
    const end = player.indexOf('\n};', start);
    assert.ok(start !== -1 && end !== -1, 'Missing share options');
    const context = {
        addCurrentTimeToURL: value => value,
        short_url: 'https://example.com/video',
        player_data: { title: 'Title', description: 'Description', thumbnail: 'image' },
    };
    vm.runInNewContext(player.slice(start, end + 3), context);
    assert.equal(context.shareOptions.url, context.short_url);
    assert.equal(context.shareOptions.embedCode, undefined);
}
