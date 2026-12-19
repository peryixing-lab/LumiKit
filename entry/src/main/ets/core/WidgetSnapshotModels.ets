export class LumiWidgetSnapshot {
  pendingTasks: number = 0;
  incompletePacks: number = 0;
  expiringItems: number = 0;
  latestFileName: string = '';
  summaryLine: string = '无需账号 · 本地处理';
  updatedAt: number = 0;
}

export function truncateWidgetLabel(text: string, maxChars: number = 16): string {
  const cleaned = typeof text === 'string' ? text.trim() : '';
  if (!cleaned) { return ''; }
  const codePoints = Array.from(cleaned);
  if (codePoints.length <= maxChars) { return cleaned; }
  return codePoints.slice(0, Math.max(1, maxChars - 1)).join('') + '…';
}

export function buildWidgetSnapshot(
  pendingTasks: number,
  incompletePacks: number,
  expiringItems: number,
  latestFileName: string,
  now: number = Date.now()
): LumiWidgetSnapshot {
  const snapshot = new LumiWidgetSnapshot();
  snapshot.pendingTasks = Number.isFinite(pendingTasks) ? Math.max(0, Math.floor(pendingTasks)) : 0;
  snapshot.incompletePacks = Number.isFinite(incompletePacks) ? Math.max(0, Math.floor(incompletePacks)) : 0;
  snapshot.expiringItems = Number.isFinite(expiringItems) ? Math.max(0, Math.floor(expiringItems)) : 0;
  snapshot.latestFileName = truncateWidgetLabel(latestFileName, 16);
  snapshot.updatedAt = Number.isFinite(now) ? now : Date.now();

  const parts: string[] = [];
  if (snapshot.pendingTasks > 0) {
    parts.push(snapshot.pendingTasks.toString() + ' 项待处理');
  }
  if (snapshot.incompletePacks > 0) {
    parts.push(snapshot.incompletePacks.toString() + ' 份未齐材料包');
  }
  if (snapshot.expiringItems > 0) {
    parts.push(snapshot.expiringItems.toString() + ' 件保修临期');
  }
  snapshot.summaryLine = parts.length ? parts.join(' · ') : '无需账号 · 本地处理';
  return snapshot;
}
