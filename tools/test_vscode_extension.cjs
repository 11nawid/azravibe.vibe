const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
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

async function check(clientPresent, supportsLsp) {
  const registered = new Map();
  const context = { subscriptions: [] };
  let runTask;
  let lspStarts = 0;
  const vscode = {
    workspace: {
      getConfiguration: () => ({ get: () => compiler }),
      getWorkspaceFolder: () => undefined,
      createFileSystemWatcher: () => ({ dispose() {} }),
    },
    window: { activeTextEditor: { document: { languageId: 'vibe', uri: { scheme: 'file' }, fileName: file } } },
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
    if (id === 'node:child_process') return {
      execFile: (executable, args, _options, done) => {
        assert.equal(executable, compiler);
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
  vm.runInNewContext(source, { require: mockedRequire, module });
  module.exports.activate(context);
  assert.equal(lspStarts, clientPresent && supportsLsp ? 1 : 0);
  await registered.get('azra.runFile')();
  const { executable, args, options } = runTask.execution;
  assert.equal(args[0], 'run');
  assert.equal(args[1], file);
  assert.equal(options.cwd, dirname(file));
  assert.equal(execFileSync(executable, args, { ...options, encoding: 'utf8' }).trim(), '42');
  await module.exports.deactivate();
}

(async () => {
  try {
    await check(false, false);
    await check(true, false);
    await check(true, true);
    console.log('Azravibe editor: native Run and optional language server checks passed.');
  } finally {
    rmSync(file);
    require('node:fs').rmdirSync(folder);
  }
})().catch((error) => { console.error(error); process.exitCode = 1; });
