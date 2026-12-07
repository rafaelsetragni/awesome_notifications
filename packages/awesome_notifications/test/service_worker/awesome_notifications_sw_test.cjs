// Unit tests of web/awesome_notifications_sw.js, in Node with a fake service
// worker global:
//   node --test test/service_worker/awesome_notifications_sw_test.cjs
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');

function load({ pages = [], openWindow = true } = {}) {
  const listeners = {};
  const opened = [];
  global.self = {
    location: { origin: 'https://app.example' },
    registration: { scope: 'https://app.example/assets/packages/awesome_notifications/web/' },
    addEventListener: (type, listener) => (listeners[type] = listener),
    skipWaiting: () => (global.self.skipped = true),
    clients: {
      claim: () => Promise.resolve('claimed'),
      matchAll: async (options) => {
        assert.deepStrictEqual(options, { type: 'window', includeUncontrolled: true });
        return pages.slice();
      },
      openWindow: openWindow ? async (url) => opened.push(url) : undefined,
    },
  };
  const file = path.join(__dirname, '../../web/awesome_notifications_sw.js');
  delete require.cache[require.resolve(file)];
  const sw = require(file);
  return { sw, listeners, opened };
}

function page(url, { focus = true, focusFails = false } = {}) {
  const page = { url, messages: [], focused: 0 };
  page.postMessage = (message) => page.messages.push(message);
  if (focus) {
    page.focus = async () => {
      if (focusFails) throw new Error('no activation');
      page.focused++;
    };
  }
  return page;
}

function notification(data) {
  const n = { tag: 'awn.7', data, closed: 0 };
  n.close = () => n.closed++;
  return n;
}

const data = {
  model: { content: { id: 7, title: 'Hi' } },
  appUrl: 'https://app.example/app/?x=1#/home',
  focus: ['', 'OPEN'],
  keep: ['PIN'],
};

async function fire(listeners, type, event) {
  let work;
  listeners[type]({ ...event, waitUntil: (promise) => (work = promise) });
  await work;
}

test('installs and claims the pages at once', async () => {
  const { listeners } = load();
  listeners.install();
  assert.strictEqual(global.self.skipped, true);
  let claimed;
  listeners.activate({ waitUntil: (promise) => (claimed = promise) });
  assert.strictEqual(await claimed, 'claimed');
});

test('a click reaches the app page and brings it to the front', async () => {
  const other = page('https://other.example/');
  const app = page('https://app.example/app/#/chat');
  const { listeners } = load({ pages: [other, app] });
  const n = notification(data);
  await fire(listeners, 'notificationclick', { notification: n, action: 'OPEN' });
  assert.deepStrictEqual(app.messages, [
    { awn: 'click', tag: 'awn.7', action: 'OPEN', model: data.model },
  ]);
  assert.strictEqual(app.focused, 1);
  assert.strictEqual(n.closed, 1);
  assert.deepStrictEqual(other.messages, []);
});

test('a silent button neither focuses nor opens; a kept one stays', async () => {
  const app = page('https://app.example/app/');
  const { listeners, opened } = load({ pages: [app] });
  const n = notification(data);
  await fire(listeners, 'notificationclick', { notification: n, action: 'PIN' });
  assert.strictEqual(n.closed, 0);
  assert.strictEqual(app.focused, 0);
  assert.strictEqual(app.messages[0].action, 'PIN');

  const closedApp = load({ pages: [] });
  await fire(closedApp.listeners, 'notificationclick', { notification: notification(data), action: 'PIN' });
  assert.deepStrictEqual(closedApp.opened, []);
  assert.deepStrictEqual(opened, []);
});

test('a body click with the app closed opens it with the launch action', async () => {
  const { listeners, opened } = load({ pages: [] });
  await fire(listeners, 'notificationclick', { notification: notification(data), action: '' });
  assert.strictEqual(opened.length, 1);
  const url = new URL(opened[0]);
  assert.strictEqual(url.pathname, '/app/');
  assert.strictEqual(url.searchParams.get('x'), '1');
  assert.strictEqual(url.hash, '#/home');
  assert.deepStrictEqual(JSON.parse(url.searchParams.get('awn_launch')), {
    awn: 'click', tag: 'awn.7', action: '', model: data.model,
  });
});

test('works without data, focus or openWindow', async () => {
  const noFocus = page('https://app.example/', { focus: false });
  const failing = page('https://app.example/', { focusFails: true });
  for (const target of [noFocus, failing]) {
    const { listeners } = load({ pages: [target] });
    await fire(listeners, 'notificationclick', { notification: notification({ focus: [''] }), action: undefined });
    assert.deepStrictEqual(target.messages[0], { awn: 'click', tag: 'awn.7', action: '', model: null });
  }
  const { listeners, opened } = load({ pages: [], openWindow: false });
  const bare = { tag: 'awn.1', close() {} };
  await fire(listeners, 'notificationclick', { notification: bare, action: '' });
  assert.deepStrictEqual(opened, []);

  const { sw } = load();
  assert.strictEqual(new URL(sw.launchUrl(undefined, { a: 1 })).pathname,
    '/assets/packages/awesome_notifications/web/');
});

test('a closing reaches the app page, when there is one', async () => {
  const app = page('https://app.example/app/');
  const { listeners } = load({ pages: [app] });
  await fire(listeners, 'notificationclose', { notification: notification(data) });
  assert.deepStrictEqual(app.messages, [{ awn: 'close', tag: 'awn.7', action: '', model: data.model }]);
  const nobody = load({ pages: [] });
  await fire(nobody.listeners, 'notificationclose', { notification: { tag: 'awn.1' } });
});

test('texts are shown as the user would read their HTML', () => {
  const { sw } = load();
  assert.strictEqual(sw.plainText('<b>Hi</b> &amp; <i>bye</i>'), 'Hi & bye');
  assert.strictEqual(sw.plainText('a<br>b<BR/>c</p>d'), 'a\nb\nc\nd');
  assert.strictEqual(sw.plainText('&lt;x&gt; &quot;q&quot; &apos;s&#39;&nbsp;!'), '<x> "q" \'s\' !');
  assert.strictEqual(sw.plainText('2 < 3 and 5 > 4'), '2 < 3 and 5 > 4');
  assert.strictEqual(sw.plainText(null), '');
});
