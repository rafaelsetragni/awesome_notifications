// The service worker of awesome_notifications on the web: it shows the
// notifications (with action buttons, which only a service worker's
// notification has) and hears their clicks and closings, even after the page
// was reloaded or closed. The page registers it; the app sets nothing up.
//
// Each notification carries, in `data`:
//   model   the notification model, sent back to the page with each event;
//   appUrl  the page that showed it, opened when a click must bring the app
//           and no page is open;
//   focus   the button keys ('' = the body) that bring the app to the front;
//   keep    the button keys that leave the notification on screen.

const LAUNCH_PARAM = 'awn_launch';

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

/** The open pages of the app, the one that showed the notification first. */
async function appPages(appUrl) {
  const pages = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  const base = appUrl ? appUrl.split('#')[0].split('?')[0] : '';
  return pages.sort((a, b) => (b.url.startsWith(base) ? 1 : 0) - (a.url.startsWith(base) ? 1 : 0));
}

function messageOf(type, notification, action) {
  const data = notification.data || {};
  return { awn: type, tag: notification.tag, action: action || '', model: data.model || null };
}

/** The page URL that starts the app with the click as its launch action. */
function launchUrl(appUrl, message) {
  const url = new URL(appUrl || self.registration.scope, self.location.origin);
  url.searchParams.set(LAUNCH_PARAM, JSON.stringify(message));
  return url.href;
}

async function onClick(notification, action) {
  const data = notification.data || {};
  const message = messageOf('click', notification, action);
  if (!(data.keep || []).includes(action)) notification.close();
  const bringsApp = (data.focus || []).includes(action);
  const pages = await appPages(data.appUrl);
  if (pages.length > 0) {
    pages[0].postMessage(message);
    if (bringsApp && pages[0].focus) {
      try {
        await pages[0].focus();
      } catch (_) {
        // Focus needs the click's user activation; nothing else to do.
      }
    }
    return;
  }
  // No page: only an action that brings the app can open it (a silent one
  // has no Dart to run).
  if (bringsApp && self.clients.openWindow) {
    await self.clients.openWindow(launchUrl(data.appUrl, message));
  }
}

async function onClose(notification) {
  const pages = await appPages((notification.data || {}).appUrl);
  if (pages.length > 0) pages[0].postMessage(messageOf('close', notification, ''));
}

self.addEventListener('notificationclick', (event) => {
  event.waitUntil(onClick(event.notification, event.action));
});

self.addEventListener('notificationclose', (event) => {
  event.waitUntil(onClose(event.notification));
});

// MARK: - Push (awesome_notifications_fcm)
//
// The app's Firebase token is bound to this worker, so its pushes arrive here.
// The payload becomes a notification model with the rules of the Android
// FCM decorator; then:
//   a visible page of the app shows it (through the core, with every add-on
//   and the four events) or receives it as silent data;
//   otherwise this worker shows it, and tells the pages it did.

const SECTIONS = ['content', 'schedule', 'actionButtons', 'localizations', 'conversation',
  'call', 'Android', 'iOS'];

/** JSON of an object (`object` true) or a list; null for anything else. */
function parseJson(raw, object) {
  if (typeof raw !== 'string' || raw.trim() === '') return null;
  try {
    const value = JSON.parse(raw);
    if (object) return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
    return Array.isArray(value) ? value : null;
  } catch (_) {
    return null;
  }
}

/** Java's String.hashCode(). */
function javaHashCode(text) {
  let hash = 0;
  for (let i = 0; i < text.length; i++) hash = (Math.imul(hash, 31) + text.charCodeAt(i)) | 0;
  return hash;
}

/** The notification id of a message, as on Android. */
function idOfMessage(messageId) {
  if (typeof messageId === 'string' && messageId !== '') {
    const match = /^.*:(\d{1,8})%/.exec(messageId);
    if (match) return parseInt(match[1], 10);
    return Math.abs(javaHashCode(messageId));
  }
  return Math.floor(Math.random() * 0x7fffffff);
}

/** `content.title` / `actionButtons.0.key` keys as nested maps and lists. */
function unflatten(flat) {
  const root = {};
  for (const [key, raw] of Object.entries(flat)) {
    const value = raw === 'true' ? true : raw === 'false' ? false : raw;
    if (raw === 'null') continue;
    const path = key.split('.');
    let node = root;
    for (let i = 0; i < path.length - 1; i++) {
      if (!node[path[i]] || typeof node[path[i]] !== 'object') node[path[i]] = {};
      node = node[path[i]];
    }
    node[path[path.length - 1]] = value;
  }
  const normalize = (value) => {
    if (!value || typeof value !== 'object') return value;
    for (const key of Object.keys(value)) value[key] = normalize(value[key]);
    const keys = Object.keys(value);
    const indexed = keys.length > 0 && keys.every((k) => /^\d+$/.test(k)) &&
      keys.map(Number).sort((a, b) => a - b).every((n, i) => n === i);
    return indexed ? keys.map(Number).sort((a, b) => a - b).map((n) => value[String(n)]) : value;
  };
  return normalize(root);
}

function deepMerge(base, override) {
  const result = { ...base };
  for (const [key, value] of Object.entries(override)) {
    const existing = result[key];
    const bothMaps = existing && value && typeof existing === 'object' && typeof value === 'object' &&
      !Array.isArray(existing) && !Array.isArray(value);
    result[key] = bothMaps ? deepMerge(existing, value) : value;
  }
  return result;
}

/** Something to show (vs. silent data). */
function isDisplayable(data, notification) {
  if (data.isSilentData === 'true') return false;
  if (notification) return true;
  return Object.keys(data).some((key) => key === 'content' || key.startsWith('content.'));
}

function nowUtc() {
  return new Date().toISOString().replace('T', ' ').substring(0, 19);
}

/** The notification model of a push (the Android FCM decorator's rules). */
function modelOfPush(data, notification, notificationId, lifeCycle) {
  const content = { id: notificationId };
  if (notification) {
    if (notification.title) content.title = notification.title;
    if (notification.body) content.body = notification.body;
    if (notification.image) {
      content.bigPicture = notification.image;
      content.notificationLayout = 'BigPicture';
    }
  }
  const payload = {};
  for (const [key, value] of Object.entries(data)) {
    if (!SECTIONS.includes(key.split('.')[0])) payload[key] = value;
  }
  if (Object.keys(payload).length > 0) content.payload = payload;
  let model = { content };

  let awesome;
  if ('content' in data) {
    const structured = parseJson(data.content, true) || {};
    const id = typeof structured.id === 'number' ? structured.id :
      (/^-?\d+$/.test(String(structured.id)) ? parseInt(structured.id, 10) : notificationId);
    awesome = { content: { ...structured, id } };
    for (const [key, object] of [['schedule', true], ['actionButtons', false],
      ['localizations', true], ['conversation', true], ['call', true]]) {
      const section = parseJson(data[key], object);
      if (section && Object.keys(section).length > 0) awesome[key] = section;
    }
  } else {
    awesome = unflatten(data);
    delete awesome.Android;
    delete awesome.iOS;
  }
  model = deepMerge(model, awesome);
  if (!model.content.createdDate) {
    model.content.createdDate = nowUtc();
    model.content.createdSource = 'Firebase';
    model.content.createdLifeCycle = lifeCycle;
  }
  return model;
}

/** The silent data of a push, as the Dart `FcmSilentData` reads it. */
function silentDataOf(data, lifeCycle) {
  const silent = { createdSource: 'Firebase', createdLifeCycle: lifeCycle, createdDate: nowUtc() };
  for (const [key, value] of Object.entries(data)) {
    if (key === 'isSilentData' || key === 'fcmSilentHandle') continue;
    silent[key] = value;
  }
  return silent;
}

/** The app's address (this worker is in assets/packages/awesome_notifications/web/). */
function appBase() {
  return new URL('../../../../', self.location.href).href;
}

/** The URL a browser loads an image from; null for what it can't. */
function imageUrl(image) {
  if (typeof image !== 'string' || image === '') return null;
  if (/^https?:\/\//.test(image)) return image;
  if (image.startsWith('asset://')) return appBase() + 'assets/' + image.substring(8);
  return null;
}

// The rules of AwesomeHtmlUtils.removeAllHtmlTags: <br> and </p> become line
// breaks, the other tags go, the basic entities are read (&amp; last).
function plainText(html) {
  if (typeof html !== 'string') return '';
  return html.replace(/<br\s*\/?>|<\/p\s*>/gi, '\n').replace(/<[a-zA-Z/!][^>]*>/g, '')
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'").replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&');
}

/** What the core's web engine would show, without the page (no channel). */
function notificationOf(model, appUrl) {
  const content = model.content || {};
  const buttons = (Array.isArray(model.actionButtons) ? model.actionButtons : []).filter(
    (b) => b && typeof b.key === 'string' && b.key !== '' && b.requireInputText !== true &&
      b.enabled !== false);
  const typeOf = (button) => (button ? button.actionType : content.actionType) || 'Default';
  const keeps = (button) => {
    const type = typeOf(button);
    if (type === 'DismissAction') return false;
    if (type === 'KeepOnTop') return true;
    return (button || content).autoDismissible === false;
  };
  const image = content.notificationLayout === 'BigPicture' ? imageUrl(content.bigPicture) : null;
  const options = {
    body: plainText(content.body),
    tag: 'awn.' + content.id,
    requireInteraction: content.locked === true,
    actions: buttons.map((b) => ({ action: b.key, title: plainText(b.label) })),
    data: {
      model,
      appUrl,
      focus: [null, ...buttons].filter((b) => typeOf(b) === 'Default').map((b) => (b ? b.key : '')),
      keep: [null, ...buttons].filter(keeps).map((b) => (b ? b.key : '')),
    },
  };
  const icon = imageUrl(content.largeIcon) || image;
  if (icon) options.icon = icon;
  if (image) options.image = image;
  return { title: plainText(content.title), options };
}

// Idempotency: a push already received (the same key: the payload's
// `idempotencyKey`, else Firebase's message id) creates nothing and emits no
// event again. The last keys are kept in the Cache API (the worker may be
// stopped between pushes); pushes are checked one at a time.
const IDEMPOTENCY_CACHE = 'awesome_notifications';
const IDEMPOTENCY_ENTRY = 'awn-idempotency-keys';
const IDEMPOTENCY_CAPACITY = 100;
let idempotencyQueue = Promise.resolve();

function idempotencyKeyOf(payload, data) {
  const own = data.idempotencyKey;
  if (typeof own === 'string' && own.trim() !== '') return own;
  const id = payload.fcmMessageId || payload.messageId;
  return typeof id === 'string' && id !== '' ? id : null;
}

/** True when `key` was already received (it is remembered otherwise). */
function isDuplicate(key) {
  if (!key || typeof caches === 'undefined') return Promise.resolve(false);
  const check = idempotencyQueue.then(async () => {
    try {
      const cache = await caches.open(IDEMPOTENCY_CACHE);
      const stored = await cache.match(IDEMPOTENCY_ENTRY);
      let recent = [];
      if (stored) {
        try {
          const parsed = await stored.json();
          if (Array.isArray(parsed)) recent = parsed;
        } catch (_) {
          recent = [];
        }
      }
      if (recent.includes(key)) return true;
      recent.push(key);
      while (recent.length > IDEMPOTENCY_CAPACITY) recent.shift();
      await cache.put(IDEMPOTENCY_ENTRY, new Response(JSON.stringify(recent)));
      return false;
    } catch (_) {
      // No storage (private mode): no idempotency rather than no push.
      return false;
    }
  });
  idempotencyQueue = check.catch(() => false);
  return check;
}

async function onPush(event) {
  let payload = null;
  try {
    payload = event.data ? event.data.json() : null;
  } catch (_) {
    payload = null;
  }
  if (!payload || typeof payload !== 'object') return;
  const data = payload.data && typeof payload.data === 'object' ? payload.data : {};
  const notification = payload.notification && typeof payload.notification === 'object' ?
    payload.notification : null;
  if (await isDuplicate(idempotencyKeyOf(payload, data))) return;
  const pages = await appPages(appBase());
  const visible = pages.find((page) => page.visibilityState === 'visible');
  const lifeCycle = visible ? 'Foreground' : pages.length > 0 ? 'Background' : 'Terminated';

  if (!isDisplayable(data, notification)) {
    // Silent data needs Dart: only a page of the app runs it.
    for (const page of visible ? [visible] : pages) {
      page.postMessage({ awn: 'silent', data: silentDataOf(data, lifeCycle) });
    }
    return;
  }
  const model = modelOfPush(data, notification,
    idOfMessage(payload.fcmMessageId || payload.messageId), lifeCycle);
  if (visible) {
    visible.postMessage({ awn: 'push', model });
    return;
  }
  const shown = notificationOf(model, appBase());
  await self.registration.showNotification(shown.title, shown.options);
  for (const page of pages) page.postMessage({ awn: 'pushShown', model });
}

self.addEventListener('push', (event) => event.waitUntil(onPush(event)));

// Exposed for the unit tests (a plain service worker ignores it).
if (typeof module !== 'undefined') {
  module.exports = {
    onClick, onClose, launchUrl, appPages, LAUNCH_PARAM, onPush, modelOfPush, unflatten,
    deepMerge, isDisplayable, idOfMessage, javaHashCode, notificationOf, imageUrl, plainText,
    silentDataOf, parseJson, appBase, isDuplicate, idempotencyKeyOf, IDEMPOTENCY_CAPACITY,
  };
}
