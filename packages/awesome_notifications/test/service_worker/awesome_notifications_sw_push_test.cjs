// Unit tests of the push side of web/awesome_notifications_sw.js:
//   node --test test/service_worker/awesome_notifications_sw_push_test.cjs
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');

const SW_URL = 'https://app.example/sub/assets/packages/awesome_notifications/web/awesome_notifications_sw.js';

/** A Cache API in memory, shared by every load (as the browser's). */
const cacheStore = new Map();
global.Response = class {
  constructor(body) { this.body = body; }
  async json() { return JSON.parse(this.body); }
};

function load(pages = [], { withCaches = true } = {}) {
  const listeners = {};
  const shown = [];
  if (withCaches) {
    global.caches = {
      open: async () => ({
        match: async (key) => cacheStore.get(key),
        put: async (key, response) => cacheStore.set(key, response),
      }),
    };
  } else {
    delete global.caches;
  }
  global.self = {
    location: { origin: 'https://app.example', href: SW_URL },
    registration: {
      scope: 'https://app.example/sub/assets/packages/awesome_notifications/web/',
      showNotification: async (title, options) => shown.push({ title, options }),
    },
    addEventListener: (type, listener) => (listeners[type] = listener),
    clients: { matchAll: async () => pages.slice() },
  };
  const file = path.join(__dirname, '../../web/awesome_notifications_sw.js');
  delete require.cache[require.resolve(file)];
  return { sw: require(file), listeners, shown };
}

function page(visibilityState) {
  const p = { url: 'https://app.example/sub/', visibilityState, messages: [] };
  p.postMessage = (m) => p.messages.push(m);
  return p;
}

async function push(listeners, payload) {
  let work;
  const data = payload === undefined ? null : {
    json: () => {
      if (payload === 'bad') throw new Error('not json');
      return payload;
    },
  };
  listeners.push({ data, waitUntil: (p) => (work = p) });
  await work;
}

test('helpers', () => {
  const { sw } = load();
  assert.strictEqual(sw.javaHashCode('Ana'), 65972);
  assert.strictEqual(sw.idOfMessage('0:1234567%abc'), 1234567);
  assert.strictEqual(sw.idOfMessage('message-id'), Math.abs(sw.javaHashCode('message-id')));
  const random = sw.idOfMessage(undefined);
  assert.ok(Number.isInteger(random) && random >= 0);
  assert.strictEqual(sw.parseJson(' ', true), null);
  assert.strictEqual(sw.parseJson('[1]', true), null);
  assert.deepStrictEqual(sw.parseJson('[1]', false), [1]);
  assert.strictEqual(sw.parseJson('{"a":1}', false), null);
  assert.strictEqual(sw.parseJson('{bad', true), null);
  assert.strictEqual(sw.parseJson(3, true), null);
  assert.strictEqual(sw.appBase(), 'https://app.example/sub/');
  assert.strictEqual(sw.imageUrl('asset://assets/a.png'), 'https://app.example/sub/assets/assets/a.png');
  assert.strictEqual(sw.imageUrl('https://x/a.png'), 'https://x/a.png');
  assert.strictEqual(sw.imageUrl('resource://drawable/a'), null);
  assert.strictEqual(sw.imageUrl(''), null);
  assert.strictEqual(sw.plainText('<b>Hi</b><br>&amp; &lt;3&gt; &quot;x&quot; &#39;y&#39;&nbsp;z'), 'Hi\n& <3> "x" \'y\' z');
  assert.strictEqual(sw.plainText(undefined), '');
  assert.deepStrictEqual(sw.deepMerge({ a: { b: 1, c: 2 }, l: [1] }, { a: { c: 3 }, l: [2], d: 4 }),
    { a: { b: 1, c: 3 }, l: [2], d: 4 });
});

test('unflatten: dots, indices, booleans and null', () => {
  const { sw } = load();
  assert.deepStrictEqual(sw.unflatten({
    'content.id': '1', 'content.locked': 'true', 'content.wakeUpScreen': 'false',
    'content.summary': 'null', 'actionButtons.0.key': 'OK', 'actionButtons.1.key': 'NO',
    'payload.2': 'x', 'payload.0': 'y',
  }), {
    content: { id: '1', locked: true, wakeUpScreen: false },
    actionButtons: [{ key: 'OK' }, { key: 'NO' }],
    payload: { 2: 'x', 0: 'y' },
  });
  assert.deepStrictEqual(sw.unflatten({ 'a.b': '1', 'a': 'x' }), { a: 'x' });
  assert.deepStrictEqual(sw.unflatten({ 'a': 'x', 'a.b': '1' }), { a: { b: '1' } });
});

test('displayable or silent', () => {
  const { sw } = load();
  assert.strictEqual(sw.isDisplayable({ content: '{}' }, null), true);
  assert.strictEqual(sw.isDisplayable({ 'content.title': 'x' }, null), true);
  assert.strictEqual(sw.isDisplayable({}, { title: 'x' }), true);
  assert.strictEqual(sw.isDisplayable({ key: 'v' }, null), false);
  assert.strictEqual(sw.isDisplayable({ content: '{}', isSilentData: 'true' }, null), false);
});

test('a model from the notification block, structured JSON or flattened keys', () => {
  const { sw } = load();
  const block = sw.modelOfPush({ order: '7' }, { title: 'T', body: 'B', image: 'https://x/i.png' }, 5, 'Foreground');
  assert.deepStrictEqual(block.content.id, 5);
  assert.strictEqual(block.content.title, 'T');
  assert.strictEqual(block.content.body, 'B');
  assert.strictEqual(block.content.bigPicture, 'https://x/i.png');
  assert.strictEqual(block.content.notificationLayout, 'BigPicture');
  assert.deepStrictEqual(block.content.payload, { order: '7' });
  assert.strictEqual(block.content.createdSource, 'Firebase');
  assert.strictEqual(block.content.createdLifeCycle, 'Foreground');
  assert.match(block.content.createdDate, /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/);

  const structured = sw.modelOfPush({
    content: JSON.stringify({ id: '42', channelKey: 'chat', title: 'Hi', createdDate: '2026-01-01 00:00:00' }),
    actionButtons: JSON.stringify([{ key: 'OK', label: 'Ok' }]),
    schedule: JSON.stringify({ interval: 60 }),
    localizations: '{}',
    conversation: 'not json',
    call: JSON.stringify({ callId: 'c' }),
    Android: '{}',
  }, null, 5, 'Background');
  assert.strictEqual(structured.content.id, 42);
  assert.strictEqual(structured.content.channelKey, 'chat');
  assert.strictEqual(structured.content.createdDate, '2026-01-01 00:00:00');
  assert.strictEqual(structured.content.createdSource, undefined);
  assert.deepStrictEqual(structured.actionButtons, [{ key: 'OK', label: 'Ok' }]);
  assert.deepStrictEqual(structured.schedule, { interval: 60 });
  assert.deepStrictEqual(structured.call, { callId: 'c' });
  assert.strictEqual('localizations' in structured, false);
  assert.strictEqual('conversation' in structured, false);
  assert.strictEqual(structured.content.payload, undefined);

  const numeric = sw.modelOfPush({ content: JSON.stringify({ id: 9 }) }, null, 5, 'Terminated');
  assert.strictEqual(numeric.content.id, 9);
  const fallback = sw.modelOfPush({ content: JSON.stringify({ id: 'x' }) }, null, 5, 'Terminated');
  assert.strictEqual(fallback.content.id, 5);
  const broken = sw.modelOfPush({ content: 'broken' }, null, 5, 'Terminated');
  assert.strictEqual(broken.content.id, 5);

  const flat = sw.modelOfPush({ 'content.title': 'Flat', 'actionButtons.0.key': 'A',
    'Android.content.color': '1', 'iOS.x': '2' }, null, 3, 'Terminated');
  assert.strictEqual(flat.content.title, 'Flat');
  assert.strictEqual(flat.content.id, 3);
  assert.deepStrictEqual(flat.actionButtons, [{ key: 'A' }]);
  assert.strictEqual('Android' in flat, false);
  assert.strictEqual('iOS' in flat, false);
});

test('the notification the worker shows by itself', () => {
  const { sw } = load();
  const shown = sw.notificationOf({
    content: { id: 7, title: '<b>Hi</b>', body: 'Body', largeIcon: 'asset://a.png', locked: true,
      notificationLayout: 'BigPicture', bigPicture: 'https://x/b.png', autoDismissible: false },
    actionButtons: [
      { key: 'OPEN', label: 'Open' },
      { key: 'PIN', label: 'Pin', actionType: 'KeepOnTop' },
      { key: 'NO', label: 'No', actionType: 'DismissAction' },
      { key: 'BG', label: 'Bg', actionType: 'SilentAction', autoDismissible: false },
      { key: 'REPLY', label: 'Reply', requireInputText: true },
      { key: 'OFF', label: 'Off', enabled: false },
      { label: 'no key' }, null,
    ],
  }, 'https://app.example/sub/');
  assert.strictEqual(shown.title, 'Hi');
  assert.strictEqual(shown.options.tag, 'awn.7');
  assert.strictEqual(shown.options.requireInteraction, true);
  assert.strictEqual(shown.options.icon, 'https://app.example/sub/assets/a.png');
  assert.strictEqual(shown.options.image, 'https://x/b.png');
  assert.deepStrictEqual(shown.options.actions.map((a) => a.action), ['OPEN', 'PIN', 'NO', 'BG']);
  assert.deepStrictEqual(shown.options.data.focus, ['', 'OPEN']);
  assert.deepStrictEqual(shown.options.data.keep, ['', 'PIN', 'BG']);
  assert.strictEqual(shown.options.data.appUrl, 'https://app.example/sub/');

  const plain = sw.notificationOf({ content: { id: 1, body: 'b', bigPicture: 'https://x/b.png' } }, 'u');
  assert.strictEqual(plain.options.icon, undefined);
  assert.strictEqual(plain.options.image, undefined);
  assert.deepStrictEqual(plain.options.actions, []);
  const imageAsIcon = sw.notificationOf({ content: { id: 1, notificationLayout: 'BigPicture',
    bigPicture: 'https://x/b.png', actionType: 'SilentAction' } }, 'u');
  assert.strictEqual(imageAsIcon.options.icon, 'https://x/b.png');
  assert.deepStrictEqual(imageAsIcon.options.data.focus, []);
  assert.deepStrictEqual(sw.notificationOf({}, 'u').options.tag, 'awn.undefined');
});

test('a push with a visible page goes to it', async () => {
  const visible = page('visible');
  const hidden = page('hidden');
  const { listeners, shown } = load([hidden, visible]);
  await push(listeners, { data: { content: JSON.stringify({ id: 4, title: 'T' }) }, fcmMessageId: 'm' });
  assert.strictEqual(shown.length, 0);
  assert.strictEqual(visible.messages[0].awn, 'push');
  assert.strictEqual(visible.messages[0].model.content.id, 4);
  assert.strictEqual(visible.messages[0].model.content.createdLifeCycle, 'Foreground');
  assert.deepStrictEqual(hidden.messages, []);

  await push(listeners, { data: { order: '1', isSilentData: 'true' } });
  assert.deepStrictEqual(visible.messages[1].awn, 'silent');
  assert.strictEqual(visible.messages[1].data.order, '1');
  assert.strictEqual(visible.messages[1].data.isSilentData, undefined);
  assert.strictEqual(visible.messages[1].data.createdLifeCycle, 'Foreground');
});

test('without a visible page the worker shows it and tells the pages', async () => {
  const hidden = page('hidden');
  const { listeners, shown } = load([hidden]);
  await push(listeners, { notification: { title: 'T', body: 'B' }, messageId: '0:77%x' });
  assert.strictEqual(shown.length, 1);
  assert.strictEqual(shown[0].title, 'T');
  assert.strictEqual(shown[0].options.tag, 'awn.77');
  assert.strictEqual(hidden.messages[0].awn, 'pushShown');
  assert.strictEqual(hidden.messages[0].model.content.createdLifeCycle, 'Background');

  await push(listeners, { data: { order: '2' } });
  assert.strictEqual(hidden.messages[1].awn, 'silent');
  assert.strictEqual(hidden.messages[1].data.createdLifeCycle, 'Background');

  const nobody = load([]);
  await push(nobody.listeners, { data: { 'content.title': 'X' }, notification: 'not a map' });
  assert.strictEqual(nobody.shown[0].options.data.model.content.createdLifeCycle, 'Terminated');
  await push(nobody.listeners, { data: { only: 'silent' } });
  await push(nobody.listeners, { data: 'not a map' });
  assert.strictEqual(nobody.shown.length, 1);
});

test('nothing for an empty or broken push', async () => {
  const visible = page('visible');
  const { listeners, shown } = load([visible]);
  await push(listeners, undefined);
  await push(listeners, 'bad');
  await push(listeners, 7);
  assert.deepStrictEqual(visible.messages, []);
  assert.deepStrictEqual(shown, []);
});

test('idempotency: a repeated push creates nothing and tells nothing again', async () => {
  cacheStore.clear();
  const visible = page('visible');
  const { listeners, sw } = load([visible]);
  const push1 = { data: { content: JSON.stringify({ id: 1, title: 'T' }) }, fcmMessageId: 'm-1' };
  await push(listeners, push1);
  await push(listeners, push1);
  assert.strictEqual(visible.messages.length, 1);

  // The sender's key wins over the message id, and holds across loads.
  const keyed = (id) => ({ data: { order: '1', idempotencyKey: 'order-1' }, fcmMessageId: id });
  await push(listeners, keyed('m-2'));
  const reloaded = load([visible]);
  await push(reloaded.listeners, keyed('m-3'));
  assert.deepStrictEqual(visible.messages.map((m) => m.awn), ['push', 'silent']);

  // Without a key, every push counts.
  await push(listeners, { data: { order: '2' } });
  await push(listeners, { data: { order: '2' } });
  assert.strictEqual(visible.messages.length, 4);

  assert.strictEqual(sw.idempotencyKeyOf({ messageId: 'x' }, { idempotencyKey: ' ' }), 'x');
  assert.strictEqual(sw.idempotencyKeyOf({}, {}), null);
});

test('idempotency: the last keys are kept, and a broken or missing store lets pushes in', async () => {
  cacheStore.clear();
  const { sw } = load();
  for (let i = 0; i <= sw.IDEMPOTENCY_CAPACITY; i++) await sw.isDuplicate('k' + i);
  assert.strictEqual(await sw.isDuplicate('k0'), false, 'the oldest one was forgotten');
  assert.strictEqual(await sw.isDuplicate('k' + sw.IDEMPOTENCY_CAPACITY), true);

  cacheStore.set('awn-idempotency-keys', { json: async () => { throw new Error('bad'); } });
  assert.strictEqual(await sw.isDuplicate('a'), false);
  assert.strictEqual(await sw.isDuplicate('a'), true);
  cacheStore.set('awn-idempotency-keys', { json: async () => ({ not: 'a list' }) });
  assert.strictEqual(await sw.isDuplicate('b'), false);

  global.caches = { open: async () => { throw new Error('blocked'); } };
  assert.strictEqual(await sw.isDuplicate('c'), false);
  const none = load([], { withCaches: false });
  assert.strictEqual(await none.sw.isDuplicate('d'), false);
  assert.strictEqual(await none.sw.isDuplicate(null), false);
});

