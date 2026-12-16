const vscode = require('vscode');
const { execFile } = require('node:child_process');
const { mkdtempSync, rmdirSync, statSync, unlinkSync, writeFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { dirname, join, normalize, resolve } = require('node:path');

let client;
let active = false;

function registerSavedFileDiagnostics(context, executable) {
  const collection = vscode.languages.createDiagnosticCollection('Azravibe');
  const pending = new Map();
  let disposed = false;
  const snapshotSupport = new Map();
  const eligible = (doc) => doc && doc.uri.scheme === 'file' && doc.languageId === 'vibe';
  const cancel = (doc) => {
    const key = doc.uri.toString();
    const previous = pending.get(key);
    pending.delete(key);
    if (previous && previous.timer) clearTimeout(previous.timer);
    if (previous && previous.process) previous.process.kill();
    collection.delete(doc.uri);
  };
  const check = (doc) => {
    if (!eligible(doc) || disposed) return;
    cancel(doc);
    const settings = vscode.workspace.getConfiguration('azra', doc.uri);
    const dirty = doc.isDirty;
    if (!vscode.workspace.isTrusted || !settings.get(
        dirty ? 'diagnosticsWhileTyping' : 'diagnosticsOnSave', true)) return;
    const key = doc.uri.toString();
    const version = doc.version;
    const request = {};
    pending.set(key, request);
    const file = doc.fileName;
    const command = executable();
    const current = () => !disposed && !doc.isClosed && doc.version === version &&
      pending.get(key) === request && vscode.workspace.isTrusted;
    const launch = () => {
      if (!current()) return;
      let folder, snapshot;
      const cleanup = () => {
        if (snapshot) { try { unlinkSync(snapshot); } catch {} }
        if (folder) { try { rmdirSync(folder); } catch {} }
      };
      const args = ['check', file];
      if (dirty) {
        const source = doc.getText();
        if (Buffer.byteLength(source, 'utf8') > 1024 * 1024) { pending.delete(key); return; }
        try {
          folder = mkdtempSync(join(tmpdir(), 'azravibe-editor-'));
          snapshot = join(folder, 'buffer.vibe');
          writeFileSync(snapshot, source, 'utf8');
        } catch {
          cleanup();
          pending.delete(key);
          return;
        }
        args.splice(1, 0, '--source');
        args.push(snapshot);
      }
      request.process = execFile(command, args, {
        cwd: dirname(file), timeout: 10000, windowsHide: true, maxBuffer: 256 * 1024,
      }, (error, stdout, stderr) => {
        cleanup();
        if (!current()) return;
        pending.delete(key);
        if (!error ||
            typeof error.code !== 'number' || error.killed) return;
        const pathKey = (path) => {
          const full = normalize(resolve(dirname(file), path));
          return process.platform === 'win32' ? full.toLowerCase() : full;
        };
        const diagnostics = [];
        for (const row of (stdout + '\n' + stderr).split(/\r?\n/)) {
          const match = /^(.+?):(\d+): error:\s+(.+)$/.exec(row);
          if (!match) continue;
          const [, source, line, message] = match;
          const current = pathKey(source) === pathKey(file);
          const index = current ? Number(line) - 1 : 0;
          if (index < 0 || index >= doc.lineCount) continue;
          const issue = new vscode.Diagnostic(doc.lineAt(index).range,
            current ? message : source + ':' + line + ': ' + message,
            vscode.DiagnosticSeverity.Error);
          issue.source = 'Azravibe';
          diagnostics.push(issue);
        }
        collection.set(doc.uri, diagnostics);
      });
    };
    if (!dirty) { launch(); return; }
    request.timer = setTimeout(() => {
      if (!current()) return;
      let support = snapshotSupport.get(command);
      if (!support) {
        support = new Promise((done) => execFile(command, ['--help'], {
          timeout: 5000, windowsHide: true, maxBuffer: 64 * 1024,
        }, (error, stdout) => done(!error && /azra check --source FILE SNAPSHOT/.test(stdout))));
        snapshotSupport.set(command, support);
      }
      support.then((supported) => {
        if (!current()) return;
        if (supported) launch();
        else pending.delete(key);
      });
    }, 400);
  };

  context.subscriptions.push(
    vscode.workspace.onDidSaveTextDocument(check),
    vscode.window.onDidChangeActiveTextEditor((editor) => check(editor && editor.document)),
    vscode.workspace.onDidChangeTextDocument(({ document }) => {
      if (eligible(document) && document.isDirty) check(document);
    }),
    vscode.workspace.onDidCloseTextDocument((document) => { if (eligible(document)) cancel(document); }),
    vscode.workspace.onDidChangeConfiguration((event) => {
      if (event.affectsConfiguration('azra')) {
        snapshotSupport.clear();
        for (const request of pending.values()) {
          if (request.timer) clearTimeout(request.timer);
          if (request.process) request.process.kill();
        }
        pending.clear();
        collection.clear();
        check(vscode.window.activeTextEditor && vscode.window.activeTextEditor.document);
      }
    }),
    { dispose() {
      disposed = true;
      for (const request of pending.values()) {
        if (request.timer) clearTimeout(request.timer);
        if (request.process) request.process.kill();
      }
      pending.clear();
      collection.dispose();
    } }
  );
  check(vscode.window.activeTextEditor && vscode.window.activeTextEditor.document);
}

function activate(context) {
  if (!vscode.workspace.isTrusted) return;
  active = true;
  const executable = () => vscode.workspace
    .getConfiguration('azra')
    .get('executable', 'azra');

  context.subscriptions.push(
    vscode.commands.registerCommand('azra.useWindowsPreview', async () => {
      const local = process.platform === 'win32' && process.env.LOCALAPPDATA;
      const path = local && join(local, 'AzravibePreview', 'bin', 'azra.exe');
      if (!path || !statSync(path, { throwIfNoEntry: false })?.isFile()) {
        vscode.window.showWarningMessage('Install the Windows preview to its default folder, or set azra.executable to a custom install path.');
        return;
      }
      const settings = vscode.workspace.getConfiguration('azra');
      await settings.update('executable', path, vscode.ConfigurationTarget.Global);
      if (settings.get('executable') !== path) {
        vscode.window.showWarningMessage('The preview is selected in user settings, but this workspace overrides azra.executable.');
      } else {
        vscode.window.showInformationMessage('Azravibe Windows preview selected for VS Code.');
      }
    }),
    vscode.commands.registerCommand('azra.runFile', async () => {
      const editor = vscode.window.activeTextEditor;
      if (!editor || editor.document.languageId !== 'vibe' || editor.document.uri.scheme !== 'file') {
        vscode.window.showInformationMessage('Open a saved .vibe file first.');
        return;
      }
      const file = editor.document.fileName;
      const scope = vscode.workspace.getWorkspaceFolder(editor.document.uri) || vscode.TaskScope.Global;
      const command = new vscode.ProcessExecution(executable(), ['run', file], { cwd: dirname(file) });
      const task = new vscode.Task({ type: 'azravibe' }, scope, 'Run Current File', 'Azravibe', command);
      await vscode.tasks.executeTask(task);
    })
  );

  // The packaged extension also works without optional Node dependencies or a language server.
  let languageClientModule;
  try {
    languageClientModule = require.resolve('vscode-languageclient/node');
  } catch (error) {
    if (error.code !== 'MODULE_NOT_FOUND') throw error;
    registerSavedFileDiagnostics(context, executable);
    return;
  }

  const configured = executable();
  execFile(configured, ['--help'], { timeout: 5000, windowsHide: true }, (error, stdout) => {
    if (!active) return;
    if (error || !/^\s*(?:azravibe|azra)(?:\.exe)?\s+lsp(?:\s|$)/mi.test(stdout)) {
      registerSavedFileDiagnostics(context, executable);
      return;
    }
    const { LanguageClient } = require(languageClientModule);
    const watcher = vscode.workspace.createFileSystemWatcher('**/*.vibe');
    context.subscriptions.push(watcher);
    client = new LanguageClient(
      'azra',
      'Azravibe Language Server',
      { command: configured, args: ['lsp'] },
      {
        documentSelector: [{ scheme: 'file', language: 'vibe' }],
        synchronize: { fileEvents: watcher },
      }
    );
    client.start().catch((error) => {
      if (!active) return;
      vscode.window.showWarningMessage('Could not start the Azravibe language server: ' + error.message);
      registerSavedFileDiagnostics(context, executable);
    });
  });
}

function deactivate() {
  active = false;
  return client ? client.stop() : undefined;
}

module.exports = { activate, deactivate };
