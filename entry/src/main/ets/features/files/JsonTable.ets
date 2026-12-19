import { deviceInfo } from '@kit.BasicServicesKit';
import { DataEngine, DataTable } from './DataEngine';
import { sendableTable } from './JsonSendable';

/**
 * Parses a flat JSON array into a table inside TaskPool. On 26.0.1+ the parse runs in the
 * shared heap via json.parseSendable(MAP), so the UI thread only receives the finished table.
 */
@Concurrent
export function parseJsonTable(text: string): DataTable {
  const cleaned = text.replace(/^\uFEFF/, '');
  if (cleaned.length > 4 * 1024 * 1024) { throw new Error('JSON 文本上限为 4 MB'); }
  try {
    if (!deviceInfo.apiAvailable('26.0.1')) { return DataEngine.fromJSON(cleaned); }
  } catch (_) {
    return DataEngine.fromJSON(cleaned);
  }
  return sendableTable(cleaned);
}
