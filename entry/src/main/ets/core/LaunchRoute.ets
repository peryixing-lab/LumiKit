export class LumiEcosystemCallback {
  app: string = '';
  action: string = '';
  noteId: string = '';
  noteTitle: string = '';
  toolId: string = '';
  createdAt: number = 0;
}

export class LumiLaunchRoute {
  toolId: string = '';
  itemId: string = '';
  sourceApp: string = '';
  callbackApp: string = '';
  callbackAction: string = '';
  callbackNoteId: string = '';
  callbackNoteTitle: string = '';
}

class LumiCardRoutePayload {
  lumiToolId?: string;
  lumiItemId?: string;
}

function isValidToolId(id: string): boolean {
  return /^[a-z0-9-]{1,64}$/.test(id);
}

function isValidItemId(id: string): boolean {
  return /^[A-Za-z0-9_-]{1,128}$/.test(id);
}

function isValidNoteId(id: string): boolean {
  return /^[A-Za-z0-9_-]{1,128}$/.test(id);
}

function sanitizeDisplayText(raw: string, maxLen: number): string {
  return (raw || '').replace(/[\r\n\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]+/g, ' ').trim().slice(0, maxLen);
}

function decodeQueryValue(raw: string): string {
  try {
    return decodeURIComponent(raw.replace(/\+/g, '%20'));
  } catch (_) {
    return '';
  }
}

function parseQueryMap(queryString: string): Map<string, string> {
  const map = new Map<string, string>();
  if (!queryString) {
    return map;
  }
  const pairs = queryString.split('&');
  for (let i = 0; i < pairs.length; i++) {
    const pair = pairs[i];
    if (!pair) {
      continue;
    }
    const eq = pair.indexOf('=');
    const key = eq >= 0 ? decodeQueryValue(pair.slice(0, eq)).trim() : decodeQueryValue(pair).trim();
    const val = eq >= 0 ? decodeQueryValue(pair.slice(eq + 1)) : '';
    if (key) {
      map.set(key, val);
    }
  }
  return map;
}

function normalizeSourceApp(raw: string): string {
  const lower = (raw || '').trim().toLowerCase();
  if (lower === 'lexinote' || lower === 'lexiglow') {
    return lower;
  }
  return '';
}

function normalizeCallbackAction(raw: string): string {
  const lower = (raw || '').trim().toLowerCase();
  if (lower === 'insert' || lower === 'import') {
    return lower;
  }
  return '';
}

/** Resolve launch parameters from deep links, app shortcuts, reminders, or service cards. */
export function resolveLaunchRoute(
  rawUri: string,
  directToolId: string,
  directItemId: string,
  cardParamsJson: string
): LumiLaunchRoute {
  const route = new LumiLaunchRoute();
  const uri = typeof rawUri === 'string' ? rawUri.trim() : '';
  if (/^lumikit:\/\//i.test(uri)) {
    const uriMatch = /^lumikit:\/\/([a-z0-9_-]+)(?:\?([^#]*))?$/i.exec(uri);
    if (!uriMatch) {
      return route;
    }
    const host = uriMatch[1].toLowerCase();
    const query = parseQueryMap(uriMatch[2] || '');
    route.sourceApp = normalizeSourceApp(query.get('source') || '');
    route.callbackApp = normalizeSourceApp(query.get('callbackApp') || '');
    route.callbackAction = normalizeCallbackAction(query.get('callbackAction') || '');
    const rawNoteId = (query.get('noteId') || '').trim();
    if (rawNoteId && isValidNoteId(rawNoteId)) {
      route.callbackNoteId = rawNoteId;
    }
    route.callbackNoteTitle = sanitizeDisplayText(query.get('noteTitle') || '', 120);

    if (host === 'inventory') {
      const rawItemId = (query.get('itemId') || '').trim();
      if (rawItemId && isValidItemId(rawItemId)) {
        route.itemId = rawItemId;
      }
      return route;
    }
    if (host === 'tool') {
      const rawToolId = (query.get('id') || '').trim().toLowerCase();
      if (rawToolId && isValidToolId(rawToolId)) {
        route.toolId = rawToolId;
      }
      return route;
    }
    return route;
  }

  const trimmedItem = typeof directItemId === 'string' ? directItemId.trim() : '';
  if (trimmedItem && isValidItemId(trimmedItem)) {
    route.itemId = trimmedItem;
    return route;
  }

  const trimmedTool = typeof directToolId === 'string' ? directToolId.trim().toLowerCase() : '';
  if (trimmedTool && isValidToolId(trimmedTool)) {
    route.toolId = trimmedTool;
    return route;
  }

  const rawParams = typeof cardParamsJson === 'string' ? cardParamsJson.trim() : '';
  if (rawParams) {
    try {
      const parsed = JSON.parse(rawParams) as LumiCardRoutePayload;
      if (parsed && typeof parsed.lumiItemId === 'string' && isValidItemId(parsed.lumiItemId.trim())) {
        route.itemId = parsed.lumiItemId.trim();
        return route;
      }
      if (parsed && typeof parsed.lumiToolId === 'string' && isValidToolId(parsed.lumiToolId.trim().toLowerCase())) {
        route.toolId = parsed.lumiToolId.trim().toLowerCase();
        return route;
      }
    } catch (_) {}
  }

  return route;
}

export function buildEcosystemCallback(
  route: LumiLaunchRoute,
  paramCallbackApp: string = '',
  paramCallbackAction: string = '',
  paramNoteId: string = '',
  paramNoteTitle: string = ''
): LumiEcosystemCallback | undefined {
  const app = normalizeSourceApp(paramCallbackApp) || route.callbackApp;
  const action = normalizeCallbackAction(paramCallbackAction) || route.callbackAction;
  if (app !== 'lexinote' || action !== 'insert') {
    return undefined;
  }
  const noteId = isValidNoteId((paramNoteId || '').trim())
    ? (paramNoteId || '').trim()
    : route.callbackNoteId;
  if (!noteId) {
    return undefined;
  }
  const cb = new LumiEcosystemCallback();
  cb.app = app;
  cb.action = action;
  cb.noteId = noteId;
  cb.noteTitle = sanitizeDisplayText(paramNoteTitle || route.callbackNoteTitle, 120);
  cb.toolId = route.toolId;
  cb.createdAt = Date.now();
  return cb;
}

export function serializeEcosystemCallback(cb: LumiEcosystemCallback): string {
  return JSON.stringify(cb);
}

export function parseEcosystemCallback(raw: string): LumiEcosystemCallback | undefined {
  if (typeof raw !== 'string' || !raw.trim()) {
    return undefined;
  }
  try {
    const parsed = JSON.parse(raw) as LumiEcosystemCallback;
    if (!parsed || parsed.app !== 'lexinote' || parsed.action !== 'insert' || !isValidNoteId(parsed.noteId || '')) {
      return undefined;
    }
    const cb = new LumiEcosystemCallback();
    cb.app = parsed.app;
    cb.action = parsed.action;
    cb.noteId = parsed.noteId.trim();
    cb.noteTitle = sanitizeDisplayText(parsed.noteTitle || '', 120);
    cb.toolId = isValidToolId((parsed.toolId || '').trim().toLowerCase()) ? parsed.toolId.trim().toLowerCase() : '';
    cb.createdAt = typeof parsed.createdAt === 'number' && Number.isFinite(parsed.createdAt) ? parsed.createdAt : 0;
    return cb;
  } catch (_) {
    return undefined;
  }
}

export function isCallbackActiveForTool(cb: LumiEcosystemCallback | undefined, toolId: string): boolean {
  if (!cb || cb.app !== 'lexinote' || cb.action !== 'insert' || !cb.noteId) {
    return false;
  }
  const cleanTool = (toolId || '').trim().toLowerCase();
  if (!cb.toolId || cb.toolId === cleanTool) {
    return true;
  }
  return cb.toolId === 'doc-scan' && cleanTool === 'image-ocr';
}

export function extractIncomingFileUris(
  streamParam: Object | undefined,
  customListParam: Object | undefined,
  customSingleParam: Object | undefined
): string[] {
  const result: string[] = [];
  const pushUri = (raw: string): void => {
    const trimmed = (raw || '').trim();
    if (!trimmed || trimmed.length > 4096) {
      return;
    }
    if (!/^(?:file|content):\/\//i.test(trimmed)) {
      return;
    }
    if (result.indexOf(trimmed) < 0 && result.length < 20) {
      result.push(trimmed);
    }
  };
  const consumeArray = (value: Object | undefined): void => {
    if (Array.isArray(value)) {
      const items = value as Object[];
      for (let i = 0; i < items.length; i++) {
        if (typeof items[i] === 'string') {
          pushUri(items[i] as string);
        }
      }
      return;
    }
    if (typeof value === 'string') {
      const trimmed = (value as string).trim();
      if (trimmed.startsWith('[')) {
        try {
          const parsed = JSON.parse(trimmed) as Object[];
          if (Array.isArray(parsed)) {
            for (let i = 0; i < parsed.length; i++) {
              if (typeof parsed[i] === 'string') {
                pushUri(parsed[i] as string);
              }
            }
          }
        } catch (_) {}
      } else {
        pushUri(trimmed);
      }
    }
  };
  consumeArray(streamParam);
  consumeArray(customListParam);
  if (typeof customSingleParam === 'string') {
    pushUri(customSingleParam as string);
  }
  return result;
}
