const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.LUMI_TYPESCRIPT || '/Applications/DevEco-Studio.app/Contents/tools/hvigor/hvigor/node_modules/typescript');

const ROOT = path.resolve(__dirname, '..');
const ETS_ROOT = path.join(ROOT, 'entry/src/main/ets');

const files = new Map();
const historyCalls = [];
const cache = new Map();

function load(relPath) {
  if (cache.has(relPath)) return cache.get(relPath);
  const fullPath = path.join(ETS_ROOT, relPath);
  const dir = path.dirname(fullPath);
  const src = fs.readFileSync(fullPath, 'utf8');
  const js = ts.transpileModule(src, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }
  }).outputText;
  const mod = { exports: {} };
  cache.set(relPath, mod.exports);
  const req = spec => {
    if (spec === './StorageService') {
      return { StorageService: { async addHistory(...args) { historyCalls.push(args); } } };
    }
    if (spec === './FileService') {
      return {
        FileService: {
          cleanName: n => String(n || 'file').replace(/[\\/:*?"<>|]+/g, '_').trim() || 'file',
          mime: n => String(n).endsWith('.png') ? 'image/png' : String(n).endsWith('.pdf') ? 'application/pdf' : 'image/jpeg',
          async writeText(_ctx, name, content) { const p = '/lumi/files/' + name; files.set(p, content); return p; }
        }
      };
    }
    if (spec.startsWith('./') || spec.startsWith('../')) {
      const targetRel = path.relative(ETS_ROOT, path.resolve(dir, spec + '.ets'));
      return load(targetRel);
    }
    if (spec === '@kit.AbilityKit') return { wantConstant: { Flags: { FLAG_AUTH_READ_URI_PERMISSION: 1 } } };
    if (spec === '@kit.CoreFileKit') {
      return {
        fileIo: { accessSync: p => files.has(p) },
        fileUri: { getUriFromPath: p => 'file://com.lovexjy.LumiKit' + p }
      };
    }
    if (spec === '@kit.ArkData') {
      return {
        uniformTypeDescriptor: {
          UniformDataType: { FILE: 'general.file' },
          getUniformDataTypeByFilenameExtension: ext => ext === '.md' ? 'general.markdown' : ''
        }
      };
    }
    if (spec === '@kit.ShareKit') return { systemShare: {} };
    throw new Error('Unmocked import: ' + spec);
  };
  vm.runInThisContext('(function(require,module,exports){' + js + '\n})', { filename: relPath })(req, mod, mod.exports);
  cache.set(relPath, mod.exports);
  return mod.exports;
}

const {
  resolveLaunchRoute,
  buildEcosystemCallback,
  serializeEcosystemCallback,
  parseEcosystemCallback,
  isCallbackActiveForTool,
  extractIncomingFileUris
} = load('core/LaunchRoute.ets');
const { EcosystemBridge, LumiSharedAsset } = load('core/EcosystemBridge.ets');

// Isolate non-rendering ArkUI methods with the same SDK doubles as the bridge.
function pageMethods(file, names, imports) {
  const source = fs.readFileSync(path.join(ETS_ROOT, file), 'utf8');
  const methods = names.map(name => {
    const match = new RegExp('^  private (?:async )?' + name + '[(]', 'm').exec(source);
    assert.ok(match, name);
    return source.slice(match.index, source.indexOf('\n  }', match.index) + 4);
  });
  const js = ts.transpileModule('class Page {\n' + methods.join('\n') + '\n}', {
    compilerOptions: { target: ts.ScriptTarget.ES2021 }
  }).outputText;
  return vm.runInNewContext(js + '\nnew Page()', imports);
}

function keyOf(markdown) {
  return JSON.parse(/^source_key: (.+)$/m.exec(markdown)[1]);
}

let passed = 0;
async function test(name, fn) {
  await require('./tests/with-timeout.cjs')(name, fn);
  passed++;
  console.log('PASS ' + name);
}

(async () => {
  await test('LumiKit version is bumped to 2.0.0 in app.json5 and oh-package.json5', async () => {
    const appJson = JSON.parse(fs.readFileSync(path.join(ROOT, 'AppScope/app.json5'), 'utf8'));
    const pkgJson = JSON.parse(fs.readFileSync(path.join(ROOT, 'entry/oh-package.json5'), 'utf8'));
    assert.equal(appJson.app.versionName, '2.0.0');
    assert.equal(pkgJson.version, '2.0.0');
  });

  await test('LaunchRoute parses v2 callback query params and stream URIs safely', async () => {
    const route = resolveLaunchRoute(
      'lumikit://tool?id=doc-scan&source=lexinote&callbackApp=lexinote&callbackAction=insert&noteId=n_99&noteTitle=%E8%AF%BE%E7%A8%8B%E7%AC%94%E8%AE%B0',
      '',
      '',
      ''
    );
    assert.equal(route.toolId, 'doc-scan');
    assert.equal(route.sourceApp, 'lexinote');
    const cb = buildEcosystemCallback(route);
    assert.ok(cb);
    assert.equal(cb.noteId, 'n_99');
    assert.equal(cb.noteTitle, '课程笔记');
    const restored = parseEcosystemCallback(serializeEcosystemCallback(cb));
    assert.deepEqual(restored.noteId, 'n_99');
    assert.equal(isCallbackActiveForTool(restored, 'doc-scan'), true);
    assert.equal(isCallbackActiveForTool(restored, 'image-ocr'), true);
    assert.equal(isCallbackActiveForTool(restored, 'analytics'), false);

    const uris = extractIncomingFileUris(
      ['file://com.lovexjy.lexinote/files/a.pdf', 'javascript:evil'],
      ['file://com.lovexjy.lexinote/files/a.pdf', 'content://media/1'],
      'file://com.lovexjy.lexinote/files/b.pdf'
    );
    assert.deepEqual(uris, [
      'file://com.lovexjy.lexinote/files/a.pdf',
      'content://media/1',
      'file://com.lovexjy.lexinote/files/b.pdf'
    ]);
  });

  await test('EcosystemBridge generates Mermaid pie chart with negative-value fallback', async () => {
    const pie = EcosystemBridge.buildAnalyticsMermaidPie('类别', [
      { label: '研发', count: 3, sum: 300 },
      { label: '设计', count: 2, sum: 120.5 }
    ], true);
    assert.ok(pie.includes('```mermaid'));
    assert.ok(pie.includes('"研发" : 300'));
    assert.ok(pie.includes('"设计" : 120.5'));

    const fallbackPie = EcosystemBridge.buildAnalyticsMermaidPie('利润', [
      { label: 'A', count: 4, sum: -50 },
      { label: 'B', count: 1, sum: 100 }
    ], true);
    assert.ok(fallbackPie.includes('"A" : 4'), 'negative sums must fall back to non-negative counts');
    assert.ok(fallbackPie.includes('"B" : 1'));
  });

  await test('EcosystemBridge.insertIntoLexiNote passes authorized asset URIs via ability.params.stream', async () => {
    files.set('/lumi/files/scan_1.jpg', 'img-bytes');
    const asset = new LumiSharedAsset();
    asset.placeholder = 'lumikit-asset://scan-0';
    asset.path = '/lumi/files/scan_1.jpg';
    asset.fileName = 'scan_1.jpg';
    asset.mime = 'image/jpeg';

    let sentWant = null;
    const ctx = { async startAbility(want) { sentWant = want; } };
    const cb = { app: 'lexinote', action: 'insert', noteId: 'note_7', noteTitle: '实验报告', toolId: 'doc-scan', createdAt: 1 };
    const snippet = EcosystemBridge.buildScanInsertMarkdown(['scan_1.jpg'], ['lumikit-asset://scan-0']);
    await EcosystemBridge.insertIntoLexiNote(ctx, cb, snippet, 'doc-scan', '扫描插回', [asset]);

    assert.ok(sentWant);
    assert.equal(sentWant.flags, 1);
    assert.equal(sentWant.uri, 'lexinote://insert?source=LumiKit&noteId=note_7');
    assert.deepEqual(sentWant.parameters['ability.params.stream'], ['file://com.lovexjy.LumiKit/lumi/files/scan_1.jpg']);
    assert.ok(sentWant.parameters.lexinoteInsertMarkdown.includes('![scan_1.jpg](lumikit-asset://scan-0)'));
    assert.equal(historyCalls.length, 1);
  });

  await test('20 scans retain input order, support retries and reach both note actions in 8/8/4 batches', async () => {
    const pages = Array.from({ length: 20 }, (_, i) => ({
      name: (i + 1) + '.jpg', mime: 'image/jpeg', id: '1700000000000_' + i + '_page.jpg', path: '/scan/' + i
    }));
    pages.forEach(page => files.set(page.path, 'image'));
    const sent = [];
    const ctx = { async startAbility(want) { sent.push(want.parameters); } };
    const scan = pageMethods('features/scanner/DocumentScanPage.ets',
      ['refreshCatalog', 'batchLabel', 'sendScanBatch'], {
        ...load('core/IncomingActions.ets'), EcosystemBridge, LumiSharedAsset,
        FileService: { list: async () => pages.slice().reverse() }, WorkbenchStore: { collections: async () => [] }
      });
    let callback = { noteId: 'test-note', noteTitle: '测试' };
    Object.assign(scan, { ctx: () => ctx, importedFiles: pages, insertOffset: 0, shareOffset: 0,
      activeCallback: () => callback, clearCallback: () => { callback = undefined; } });
    await scan.refreshCatalog();
    await scan.sendScanBatch(true);
    assert.equal(scan.insertOffset, 8);
    assert.ok(callback);
    files.delete(pages[10].path);
    await scan.sendScanBatch(true);
    assert.equal(scan.isError, true);
    assert.equal(sent.length, 1);
    assert.equal(scan.insertOffset, 8);
    files.set(pages[10].path, 'image');
    await scan.sendScanBatch(true);
    await scan.sendScanBatch(true);
    assert.equal(callback, undefined);
    for (let i = 0; i < 3; i++) await scan.sendScanBatch(false);
    for (const group of [sent.slice(0, 3), sent.slice(3)]) {
      const batches = group.map(p => JSON.parse(p.lexinoteAssetMeta));
      assert.deepEqual(batches.map(b => b.length), [8, 8, 4]);
      assert.deepEqual(batches.flat().map(a => a.fileName), pages.map(p => p.name));
    }
    assert.equal(new Set(sent.slice(3).map(p => keyOf(p.lexinoteMarkdownContent))).size, 3);
    await assert.rejects(EcosystemBridge.insertIntoLexiNote(ctx, {}, 'test', 'scan', 'scan', Array(9).fill({})), /8/);
    assert.equal(sent.length, 6);
  });

  await test('same-name files and sheets have distinct keys and fallback titles, repeat sync keeps the key', () => {
    const id = EcosystemBridge.workspaceSourceId('1700000000000_1_合同.jpg');
    const other = EcosystemBridge.workspaceSourceId('1700000000000_2_合同.jpg');
    const ocr = (file, title) => EcosystemBridge.buildOcrNoteMarkdown(title, '文字', '合同.jpg', undefined, '', file);
    const report = sheet => EcosystemBridge.buildAnalyticsReportMarkdown('台账',
      { headers: ['数量'], rows: [['2']] }, 0, 0, { count: 1, sum: 2, min: 2, max: 2, mean: 2 }, [],
      undefined, '', false, id + '-s' + sheet);
    assert.equal(keyOf(ocr(id, '合同')), keyOf(ocr(id, '改名')));
    for (const [a, b] of [[ocr(id, '合同'), ocr(other, '合同')], [report(1), report(2)]]) {
      assert.notEqual(keyOf(a), keyOf(b));
      assert.notEqual(EcosystemBridge.extractFrontmatterTitle(a), EcosystemBridge.extractFrontmatterTitle(b));
      assert.match(a, /<!-- lumikit:\/\/sync\/start -->[\s\S]+<!-- lumikit:\/\/sync\/end -->/);
    }
  });

  await test('incoming PDF opens the dedicated security page with the selected file', async () => {
    const incoming = load('core/IncomingActions.ets');
    const pdf = { path: '/workspace/document.pdf', mime: 'application/pdf' };
    const index = pageMethods('pages/Index.ets', ['chooseIncoming', 'openTool'], {
      ...incoming, PdfProtectRouteParam: class {},
      LumiDialog: { choose: async (_ui, _title, labels) => labels.indexOf('水印 / 签名 / 加密') }
    });
    let route;
    Object.assign(index, { workspace: [pdf], getUIContext: () => ({}), refresh: async () => {},
      pushOrReplaceToolRoute: (name, param) => { route = [name, param.filePath]; } });
    await index.chooseIncoming([pdf.path]);
    assert.deepEqual(route, ['pdf-protect', pdf.path]);
  });

  await test('PDF processing tasks register progress callbacks before execution', () => {
    for (const [file, worker] of [['files/PdfProtectPage', 'processFiles'], ['materials/MaterialPacksPage', 'executeMaterialFix']]) {
      const src = fs.readFileSync(path.join(ETS_ROOT, 'features', file + '.ets'), 'utf8');
      const start = src.indexOf('new taskpool.Task(' + worker + ',');
      const end = src.indexOf('taskpool.execute(task)', start);
      assert.ok(start >= 0 && end > start);
      assert.match(src.slice(start, end), /task\.onReceiveData\([\s\S]*TaskManager\.progress\(/);
    }
  });

  console.log(`${passed} LumiKit 2.0 ecosystem v2 checks passed.`);
})().catch(error => {
  console.error(error);
  process.exit(1);
});
