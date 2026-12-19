const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const sdk = process.env.HARMONY_SDK_HOME || '/Applications/DevEco-Studio.app/Contents/sdk/default';
const ts = require(path.join(sdk, 'openharmony/ets/build-tools/ets-loader/node_modules/typescript'));
const repoRoot = path.resolve(__dirname, '..');
const etsRoot = path.join(repoRoot, 'entry/src/main/ets');

function load(relative) {
  const source = fs.readFileSync(path.join(etsRoot, relative), 'utf8');
  const result = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
    reportDiagnostics: true
  });
  assert.equal(result.diagnostics.length, 0, result.diagnostics.map(d => d.messageText).join('\n'));
  const exports = {};
  vm.runInNewContext(result.outputText, {
    exports,
    require(name) { throw Error('Unexpected runtime dependency: ' + name); },
    Date, Math, Array, Set, Map, Number, String, JSON, Error, RegExp
  });
  return exports;
}

const { HOME_INTENTS, findHomeIntent } = load('core/HomeIntents.ets');
const { LaunchRoute, resolveLaunchRoute } = { ...load('core/LaunchRoute.ets') };
const {
  LumiPdfSecurityOptions,
  LUMI_WATERMARK_PRESETS,
  validatePdfSecurityOptions,
  computeSignaturePlacement
} = load('features/files/PdfSecurityModels.ets');
const { buildWidgetSnapshot, truncateWidgetLabel } = load('core/WidgetSnapshotModels.ets');
const { ToolRegistry } = load('core/ToolRegistry.ets');

let passed = 0;
function test(name, run) { run(); passed++; console.log('PASS', name); }

test('home intents expose 4 actionable tasks with valid routes and presets', () => {
  assert.equal(HOME_INTENTS.length, 4);
  assert.equal(new Set(Array.from(HOME_INTENTS, item => item.id)).size, 4);
  for (const intent of HOME_INTENTS) {
    assert.ok(intent.title && intent.subtitle && intent.icon);
    assert.ok(['doc-scan', 'pdf-protect', 'fileTool', 'workflow'].includes(intent.routeKind));
  }
  const pdf2mb = findHomeIntent('compress-pdf-2mb');
  assert.equal(pdf2mb.toolId, 'pdf-compress');
  assert.equal(pdf2mb.presetTargetMB, '2');
  const photo = findHomeIntent('shrink-photo');
  assert.equal(photo.toolId, 'image-compress');
  assert.equal(photo.presetTargetMB, '0.5');
  assert.equal(photo.presetFormat, 1);
  assert.equal(findHomeIntent('non-existent'), undefined);
});

test('PDF security validation enforces non-empty actions, length bounds, and ASCII passwords', () => {
  assert.ok(LUMI_WATERMARK_PRESETS.length >= 3);
  assert.throws(() => validatePdfSecurityOptions(new LumiPdfSecurityOptions()), /至少选择一项/);

  const longWm = new LumiPdfSecurityOptions();
  longWm.watermarkText = '水'.repeat(81);
  assert.throws(() => validatePdfSecurityOptions(longWm), /80/);

  const badPass = new LumiPdfSecurityOptions();
  badPass.securityMode = 'encrypt';
  badPass.newPassword = '中文密码';
  assert.throws(() => validatePdfSecurityOptions(badPass), /ASCII/);

  badPass.newPassword = '';
  assert.throws(() => validatePdfSecurityOptions(badPass), /ASCII/);

  const valid = new LumiPdfSecurityOptions();
  valid.watermarkText = '仅供使用';
  valid.signatureImagePath = '/sandbox/sig.png';
  valid.signaturePage = 2;
  valid.securityMode = 'encrypt';
  valid.newPassword = 'Lumi#2026!';
  assert.doesNotThrow(() => validatePdfSecurityOptions(valid));
});

test('signature placement computes non-overlapping corner coordinates and clamps small pages', () => {
  const left = computeSignaturePlacement(595, 842, 400, 160, 'bottom-left', 0.24);
  const center = computeSignaturePlacement(595, 842, 400, 160, 'bottom-center', 0.24);
  const right = computeSignaturePlacement(595, 842, 400, 160, 'bottom-right', 0.24);
  assert.ok(left.x < center.x && center.x < right.x);
  assert.ok(left.y >= 0 && right.x + right.width <= 595);
  assert.ok(Math.abs(left.width / left.height - 400 / 160) < 0.01);

  const tiny = computeSignaturePlacement(40, 40, 800, 100, 'bottom-right', 0.24);
  assert.ok(tiny.x >= 0 && tiny.y >= 0);
  assert.ok(tiny.x + tiny.width <= 40 && tiny.y + tiny.height <= 40);
});

test('launch route parser resolves deep links, shortcuts, and widget params while filtering invalid IDs', () => {
  const deepTool = resolveLaunchRoute('lumikit://tool?id=DOC-SCAN', '', '', '');
  assert.equal(deepTool.toolId, 'doc-scan');
  assert.equal(deepTool.itemId, '');

  const deepItem = resolveLaunchRoute('lumikit://inventory?itemId=item_12', '', '', '');
  assert.equal(deepItem.itemId, 'item_12');
  assert.equal(deepItem.toolId, '');

  const shortcut = resolveLaunchRoute('', 'pdf-protect', '', '');
  assert.equal(shortcut.toolId, 'pdf-protect');

  const widget = resolveLaunchRoute('', '', '', JSON.stringify({ lumiToolId: 'material-packs' }));
  assert.equal(widget.toolId, 'material-packs');

  const rejected = resolveLaunchRoute('', '../evil', 'bad/id', '{"lumiToolId":"bad tool"}');
  assert.equal(rejected.toolId, '');
  assert.equal(rejected.itemId, '');
});

test('widget snapshot summarizes pending items and safely truncates long Unicode filenames', () => {
  const empty = buildWidgetSnapshot(0, 0, 0, '');
  assert.equal(empty.summaryLine, '无需账号 · 本地处理');
  assert.equal(empty.latestFileName, '');

  const busy = buildWidgetSnapshot(2, 1, 3, '这是一个超级无敌长的最终材料结果名称文件.pdf', 123456);
  assert.equal(busy.summaryLine, '2 项待处理 · 1 份未齐材料包 · 3 件保修临期');
  assert.equal(busy.updatedAt, 123456);
  assert.ok(Array.from(busy.latestFileName).length <= 16);
  assert.ok(busy.latestFileName.endsWith('…'));
  assert.equal(truncateWidgetLabel('短文件名.pdf', 16), '短文件名.pdf');
});

test('module, shortcuts, form, string, and router_map contracts are consistent and files exist', () => {
  const readJson5 = rel => ts.readConfigFile(path.join(repoRoot, rel), p => fs.readFileSync(p, 'utf8')).config;
  const appCfg = readJson5('AppScope/app.json5');
  const modCfg = readJson5('entry/src/main/module.json5');
  const shortcutsCfg = readJson5('entry/src/main/resources/base/profile/shortcuts_config.json');
  const formCfg = readJson5('entry/src/main/resources/base/profile/form_config.json');
  const routerCfg = readJson5('entry/src/main/resources/base/profile/router_map.json');
  const pagesCfg = readJson5('entry/src/main/resources/base/profile/main_pages.json');
  const stringEntries = readJson5('entry/src/main/resources/base/element/string.json').string;
  const stringMap = new Set(stringEntries.map(entry => entry.name));

  const mainAbility = modCfg.module.abilities.find(a => a.name === 'EntryAbility');
  assert.ok(mainAbility.metadata.some(m => m.name === 'ohos.ability.shortcuts' && m.resource === '$profile:shortcuts_config'));

  const formExt = modCfg.module.extensionAbilities.find(e => e.type === 'form');
  assert.ok(formExt && formExt.name === 'EntryFormAbility');
  assert.ok(fs.existsSync(path.join(repoRoot, 'entry/src/main', formExt.srcEntry.replace(/^\.\//, ''))));
  assert.ok(formExt.metadata.some(m => m.name === 'ohos.extension.form' && m.resource === '$profile:form_config'));

  assert.ok(shortcutsCfg.shortcuts.length >= 4);
  for (const sc of shortcutsCfg.shortcuts) {
    assert.ok(sc.label.startsWith('$string:'));
    assert.ok(stringMap.has(sc.label.replace('$string:', '')), sc.label);
    assert.ok(sc.icon.startsWith('$media:'));
    const mediaStem = sc.icon.replace('$media:', '');
    const hasMedia = ['.svg', '.png', '.jpg'].some(ext =>
      fs.existsSync(path.join(repoRoot, 'entry/src/main/resources/base/media', mediaStem + ext))
    );
    assert.ok(hasMedia, sc.icon);
    const targetWant = sc.wants[0];
    assert.equal(targetWant.bundleName, appCfg.app.bundleName);
    const toolId = targetWant.parameters.lumiToolId;
    assert.ok(/^[\x00-\x7F]+$/.test(toolId));
    assert.ok(ToolRegistry.find(toolId) || ['material-packs', 'file-workspace'].includes(toolId), toolId);
  }

  const widget = formCfg.forms[0];
  assert.equal(widget.uiSyntax, 'arkts');
  assert.ok(stringMap.has(widget.displayName.replace('$string:', '')));
  assert.ok(stringMap.has(widget.description.replace('$string:', '')));
  assert.ok(fs.existsSync(path.join(repoRoot, 'entry/src/main', widget.src.replace(/^\.\//, ''))));
  assert.ok(!pagesCfg.src.some(p => p.includes('WidgetCard')));

  for (const route of routerCfg.routerMap) {
    assert.ok(fs.existsSync(path.join(repoRoot, 'entry', route.pageSourceFile)), route.pageSourceFile);
  }
});

test('26.0.1 adaptation batches keep dialogs centralized and heavy work off the UI thread', () => {
  const read = rel => fs.readFileSync(path.join(etsRoot, rel), 'utf8');
  const index = read('pages/Index.ets');
  const dialog = read('core/LumiDialog.ets');
  const ability = read('entryability/EntryAbility.ets');
  const jsonTable = read('features/files/JsonTable.ets');
  const jsonSendable = read('features/files/JsonSendable.ets');
  const fileTools = read('features/files/FileToolsPage.ets');
  const backup = read('core/PortableBackup.ets');

  assert.ok(index.includes('.configuration(') && index.includes('recyclePagesOnLowMemory: true'));
  assert.ok(index.includes('preloadPath(new NavPathInfo('));
  assert.ok(index.includes("@Watch('handleWindowFocus')"));
  assert.ok(dialog.includes('getDialogPresenter()'));
  assert.ok(dialog.includes('showDialog('));
  assert.ok(dialog.includes('showActionMenu('));
  assert.ok(jsonTable.includes("deviceInfo.apiAvailable('26.0.1')"));
  assert.ok(jsonSendable.includes('JSON.parseSendable('));
  assert.ok(jsonSendable.includes('JSON.ParseReturnType.MAP'));
  assert.ok(fileTools.includes('taskpool.execute(parseJsonTable'));
  assert.ok(backup.includes('taskpool.execute(parseManifestText'));
  assert.ok(ability.includes('onWindowFocusStateChange('));
  assert.ok(ability.includes('registerExternalLogManager('));

  const allEts = [];
  const walk = dir => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) { walk(full); }
      else if (entry.name.endsWith('.ets')) { allEts.push(full); }
    }
  };
  walk(etsRoot);
  for (const file of allEts) {
    if (file.endsWith('core/LumiDialog.ets')) { continue; }
    const source = fs.readFileSync(file, 'utf8');
    assert.ok(!source.includes('getPromptAction().showDialog('), file);
    assert.ok(!source.includes('getPromptAction().showActionMenu('), file);
  }
});

console.log(`${passed} usability feature and contract tests passed.`);
