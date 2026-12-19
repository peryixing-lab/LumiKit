import { JSON, collections, lang } from '@kit.ArkTS';
import { DataEngine, DataTable } from './DataEngine';

type JsonValue = lang.ISendable | null | undefined;

function isSendableArray(value: JsonValue): boolean {
  return value !== null && value !== undefined && typeof value === 'object' &&
    typeof (value as collections.Array<JsonValue>).length === 'number';
}

function isSendableMap(value: JsonValue): boolean {
  return value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value) &&
    typeof (value as collections.Map<string, JsonValue>).get === 'function';
}

function arrayItems(value: collections.Array<JsonValue>): JsonValue[] {
  const items: JsonValue[] = [];
  for (let index = 0; index < value.length; index++) { items.push(value[index]); }
  return items;
}

/** Arrays may arrive as collections.Array or as a numeric-key Sendable Map. */
function rootItems(root: JsonValue): JsonValue[] {
  if (Array.isArray(root)) { return (root as JsonValue[]).slice(); }
  if (isSendableArray(root)) { return arrayItems(root as collections.Array<JsonValue>); }
  if (isSendableMap(root)) {
    const map = root as collections.Map<string, JsonValue>;
    const items: JsonValue[] = [];
    for (let index = 0; index < map.size; index++) {
      const key = index.toString();
      if (!map.has(key)) { throw new Error('JSON 必须为 1 至 20,000 条扁平对象组成的数组'); }
      items.push(map.get(key));
    }
    return items;
  }
  throw new Error('JSON 必须为 1 至 20,000 条扁平对象组成的数组');
}

function cellText(value: JsonValue): string {
  if (value === null || value === undefined) { return ''; }
  if (typeof value === 'string') { return value as string; }
  if (typeof value === 'number') { return (value as number).toString(); }
  if (typeof value === 'boolean') { return (value as boolean) ? 'true' : 'false'; }
  throw new Error('不支持嵌套对象或数组，请先将 JSON 展平');
}

/** Builds a table from json.parseSendable(MAP) output in the shared heap. */
export function sendableTable(cleaned: string): DataTable {
  const options: JSON.ParseOptions = {
    bigIntMode: JSON.BigIntMode.DEFAULT,
    parseReturnType: JSON.ParseReturnType.MAP
  };
  const root = JSON.parseSendable(cleaned, undefined, options) as JsonValue;
  const input = rootItems(root);
  if (input.length === 0 || input.length > DataEngine.MAX_ROWS) {
    throw new Error('JSON 必须为 1 至 20,000 条扁平对象组成的数组');
  }
  const headers: string[] = [];
  const headerSet = new Set<string>();
  for (const item of input) {
    if (!isSendableMap(item)) { throw new Error('每一条记录必须是对象'); }
    const record = item as collections.Map<string, JsonValue>;
    record.forEach((_value: JsonValue, key: string) => {
      if (!headerSet.has(key)) {
        if (headerSet.size >= 100) { throw new Error('JSON 对象需要 1 至 100 个字段'); }
        headerSet.add(key);
        headers.push(key);
      }
    });
  }
  if (headers.length === 0) { throw new Error('JSON 对象需要 1 至 100 个字段'); }
  const rows: string[][] = input.map((item: JsonValue) => {
    const record = item as collections.Map<string, JsonValue>;
    return headers.map((key: string) => cellText(record.get(key)));
  });
  return { headers: headers, rows: rows };
}
