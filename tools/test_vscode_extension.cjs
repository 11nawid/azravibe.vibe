const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, rmSync, writeFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { dirname, join, resolve } = require('node:path');
const vm = require('node:vm');

if (!process.argv[2]) throw new Error('Usage: node tools/test_vscode_extension.cjs <native compiler>');
const compiler = resolve(process.argv[2]);
const source = readFileSync(join(__dirname, '../editors/vscode/extension.js'), 'utf8');
const folder = mkdtempSync(join(tmpdir(), 'Azravibe editor test '));
const file = join(folder, 'hello from editor.vibe');
writeFileSync(file, 'say 42\n');

async function check(clientPresent, supportsLsp, trusted = true) {
  const registered = new Map();
  const context = { subscriptions: [] };
  let runTask;
  let lspStarts = 0;
  let diagnostics = [];
  let save;
  let change;
  let checks = 0;
  let previewInstalled = false;
  let selected = compiler;
  let warnings = 0;
  let notices = 0;
  let buffer = '';
  let liveChecks = 0;
  const preview = join(folder, 'AzravibePreview', 'bin', 'azra.exe');
  const doc = {
    uri: { scheme: 'file', toString: () => file }, fileName: file, languageId: 'vibe',
    lineCount: 2, version: 1, isDirty: false, getText: () => buffer, lineAt: (line) => ({ range: { line } }),
  };
  const vscode = {
    workspace: {
      isTrusted: trusted,
      getConfiguration: () => ({
        get: (name, fallback) => name === 'executable' ? selected : fallback,
        update: async (name, value, target) => {
          assert.equal(name, 'executable');
          assert.equal(target, 1);
          selected = value;
        },
      }),
      onDidSaveTextDocument: (handler) => { save = handler; },
      onDidChangeTextDocument: (handler) => { change = handler; },
      onDidCloseTextDocument() {},
      onDidChangeConfiguration() {},
      getWorkspaceFolder: () => undefined,
      createFileSystemWatcher: () => ({ dispose() {} }),
    },
    window: {
      activeTextEditor: { document: doc }, onDidChangeActiveTextEditor() {},
      showWarningMessage: () => { warnings++; },
      showInformationMessage: () => { notices++; },
    },
    ConfigurationTarget: { Global: 1 },
    languages: { createDiagnosticCollection: () => ({
      set: (_uri, entries) => { diagnostics = entries; },
      delete: () => { diagnostics = []; },
      clear: () => { diagnostics = []; },
      dispose() {},
    }) },
    DiagnosticSeverity: { Error: 0 },
    Diagnostic: class {
      constructor(range, message, severity) { Object.assign(this, { range, message, severity }); }
    },
    TaskScope: { Global: 1 },
    ProcessExecution: class {
      constructor(executable, args, options) { Object.assign(this, { executable, args, options }); }
    },
    Task: class {
      constructor(_definition, _scope, _name, _source, execution) { this.execution = execution; }
    },
    tasks: { executeTask: async (task) => { runTask = task; } },
    commands: {
      registerCommand: (id, handler) => { registered.set(id, handler); return { dispose() {} }; },
    },
  };
  const mockedRequire = (id) => {
    if (id === 'vscode') return vscode;
    if (id === 'node:fs') return { ...require('node:fs'), statSync: (path) => {
      assert.equal(path, preview);
      return previewInstalled ? { isFile: () => true } : undefined;
    } };
    if (id === 'node:child_process') return {
      execFile: (executable, args, _options, done) => {
        assert.equal(executable, compiler);
        if (args[0] === 'check') {
          checks++;
          if (args[1] === '--source') {
            liveChecks++;
            assert.equal(args[2], file);
            assert.equal(readFileSync(args[3], 'utf8'), buffer);
          } else {
            assert.equal(args[1], file);
          }
          const result = spawnSync(compiler, args, { encoding: 'utf8' });
          assert.equal(result.error, undefined);
          done(result.status ? { code: result.status } : null, result.stdout, result.stderr);
          return { kill() {} };
        }
        assert.equal(args.join(), '--help');
        const help = supportsLsp ? '    azra lsp  language server\n' : execFileSync(compiler, args, { encoding: 'utf8' });
        done(null, help);
      },
    };
    if (id === 'client') return { LanguageClient: class {
      start() { lspStarts++; return Promise.resolve(); }
      stop() { return Promise.resolve(); }
    } };
    return require(id);
  };
  mockedRequire.resolve = () => {
    if (clientPresent) return 'client';
    throw Object.assign(new Error('Not packaged'), { code: 'MODULE_NOT_FOUND' });
  };
  const module = { exports: {} };
  vm.runInNewContext(source, { require: mockedRequire, module,
    Buffer, setTimeout, clearTimeout,
    process: { platform: 'win32', env: { LOCALAPPDATA: folder } } });
  module.exports.activate(context);
  if (!trusted) {
    assert.equal(registered.size, 0);
    assert.equal(checks, 0);
    return;
  }
  assert.equal(lspStarts, clientPresent && supportsLsp ? 1 : 0);
  await registered.get('azra.runFile')();
  const { executable, args, options } = runTask.execution;
  assert.equal(args[0], 'run');
  assert.equal(args[1], file);
  assert.equal(options.cwd, dirname(file));
  assert.equal(execFileSync(executable, args, { ...options, encoding: 'utf8' }).trim(), '42');
  if (!clientPresent || !supportsLsp) {
    assert.equal(checks, 1);
    assert.equal(diagnostics.length, 0);
    writeFileSync(file, 'say 42\nset x to\n');
    doc.version++;
    save(doc);
    assert.equal(diagnostics.length, 1);
    assert.equal(diagnostics[0].range.line, 1);
    assert.match(diagnostics[0].message, /expected a value after to/);
    doc.isDirty = true;
    change({ document: doc });
    assert.equal(diagnostics.length, 0);
    save(doc);
    assert.equal(checks, 2, 'An unsaved buffer should not run the compiler');
    doc.isDirty = false;
    writeFileSync(file, 'say 42\n');
    save(doc);
    assert.equal(checks, 3);
    assert.equal(diagnostics.length, 0);
    if (execFileSync(compiler, ['--help'], { encoding: 'utf8' }).includes('check --source FILE SNAPSHOT')) {
      doc.isDirty = true;
      doc.version++;
      buffer = 'say 42\nset x to\n';
      change({ document: doc });
      await new Promise((done) => setTimeout(done, 550));
      assert.equal(liveChecks, 1);
      assert.equal(diagnostics[0].range.line, 1);
      assert.equal(readFileSync(file, 'utf8'), 'say 42\n');
      doc.version++;
      buffer = 'say 42\n';
      change({ document: doc });
      await new Promise((done) => setTimeout(done, 550));
      assert.equal(liveChecks, 2);
      assert.equal(diagnostics.length, 0);
    }
  } else {
    assert.equal(checks, 0, 'The language server owns diagnostics when available');
  }
  const selectPreview = registered.get('azra.useWindowsPreview');
  assert.equal(selected, compiler, 'Activating must preserve the existing compiler');
  await selectPreview();
  assert.equal(warnings, 1);
  assert.equal(selected, compiler);
  previewInstalled = true;
  await selectPreview();
  assert.equal(notices, 1);
  assert.equal(selected, preview);
  await module.exports.deactivate();
}

(async () => {
  try {
    await check(false, false);
    await check(true, false);
    await check(true, true);
    await check(true, true, false);
    console.log('Azravibe editor: native Run, saved-file errors, and optional language server checks passed.');
  } finally {
    rmSync(file);
    require('node:fs').rmdirSync(folder);
  }
})().catch((error) => { console.error(error); process.exitCode = 1; });
