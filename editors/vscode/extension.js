const vscode = require('vscode');
const { execFile, spawn } = require('node:child_process');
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

// Dependency-free client for the opt-in native server in the offline VSIX.
function startNativeEditor(executable, fallback) {
  const selector = { scheme: 'file', language: 'vibe' };
  const collection = vscode.languages.createDiagnosticCollection('Azravibe Native');
  const events = [];
  const documents = new Map();
  const requests = new Map();
  let sequence = 0;
  let ready = false;
  let disposed = false;
  let pending = Buffer.alloc(0);
  const maxFrame = 2 * 1024 * 1024;
  const roots = vscode.workspace.workspaceFolders || [];
  const root = roots.length === 1 && roots[0].uri.scheme === 'file' ? roots[0].uri : null;
  let child;
  try {
    child = spawn(executable, ['lsp'], {
      cwd: root?.fsPath, windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'],
    });
  } catch {
    collection.dispose();
    fallback();
    return;
  }
  const eligible = (doc) => doc?.uri.scheme === selector.scheme && doc.languageId === selector.language;
  const send = (body) => {
    if (!child.stdin.writable) return false;
    const json = Buffer.from(JSON.stringify({ jsonrpc: '2.0', ...body }), 'utf8');
    if (json.length > maxFrame) return false;
    child.stdin.write(Buffer.concat([Buffer.from('Content-Length: ' + json.length + '\r\n\r\n'), json]));
    return true;
  };
  const ask = (method, params, timeout = 5000) => new Promise((resolve, reject) => {
    const id = ++sequence;
    const timer = setTimeout(() => {
      requests.delete(id);
      reject(new Error('Azravibe editor request timed out'));
    }, timeout);
    requests.set(id, { resolve, reject, timer });
    if (!send({ id, method, params })) {
      clearTimeout(timer);
      requests.delete(id);
      reject(new Error('Azravibe editor request could not be sent'));
    }
  });
  const stop = (failed) => {
    if (disposed) return Promise.resolve();
    disposed = true;
    for (const event of events) event.dispose();
    for (const item of documents.values()) clearTimeout(item.timer);
    documents.clear();
    collection.dispose();
    for (const request of requests.values()) {
      clearTimeout(request.timer);
      request.reject(new Error('Azravibe editor server stopped'));
    }
    requests.clear();
    if (failed || !ready) {
      child.kill();
      if (failed && active) fallback();
      return Promise.resolve();
    }
    return ask('shutdown', null, 1000).then(() => {
      send({ method: 'exit' });
      child.stdin.end();
    }, () => child.kill());
  };
  const range = (span) => new vscode.Range(
    span.start.line, span.start.character, span.end.line, span.end.character,
  );
  const publish = (item) => {
    const { document: doc, report } = item;
    const settings = vscode.workspace.getConfiguration('azra', doc.uri);
    if (!report || report.version !== doc.version ||
        !settings.get(doc.isDirty ? 'diagnosticsWhileTyping' : 'diagnosticsOnSave', true)) {
      collection.delete(doc.uri);
      return;
    }
    try {
      const entries = report.diagnostics.map((data) => {
        const issue = new vscode.Diagnostic(range(data.range), data.message, vscode.DiagnosticSeverity.Error);
        issue.source = 'Azravibe';
        if (Array.isArray(data.relatedInformation)) {
          issue.relatedInformation = data.relatedInformation.map((detail) =>
            new vscode.DiagnosticRelatedInformation(
              new vscode.Location(vscode.Uri.parse(detail.location.uri), range(detail.location.range)), detail.message,
            ));
        }
        return issue;
      });
      collection.set(doc.uri, entries);
    } catch { collection.delete(doc.uri); }
  };
  const diagnostics = (params) => {
    const item = documents.get(params?.uri);
    if (!item || !Array.isArray(params.diagnostics) || params.version !== item.document.version) return;
    item.report = params;
    publish(item);
  };
  const onMessage = (message) => {
    if (message?.method === 'textDocument/publishDiagnostics' && !disposed) {
      diagnostics(message.params);
    } else if (requests.has(message?.id)) {
      const request = requests.get(message.id);
      requests.delete(message.id);
      clearTimeout(request.timer);
      if (message.error) request.reject(new Error('Azravibe editor request failed'));
      else request.resolve(message.result);
    }
  };
  child.stdout.on('data', (chunk) => {
    pending = Buffer.concat([pending, chunk]);
    while (pending.length) {
      const boundary = pending.indexOf('\r\n\r\n');
      if (boundary < 0) {
        if (pending.length > 4096) stop(true);
        return;
      }
      const length = /^Content-Length: ([0-9]+)$/im.exec(pending.toString('ascii', 0, boundary + 1));
      const bytes = Number(length?.[1]);
      if (boundary > 4096 || !Number.isSafeInteger(bytes) || bytes <= 0 || bytes > maxFrame) {
        stop(true);
        return;
      }
      const start = boundary + 4, end = start + bytes;
      if (pending.length < end) return;
      let message;
      try { message = JSON.parse(pending.toString('utf8', start, end)); }
      catch { stop(true); return; }
      pending = pending.subarray(end);
      onMessage(message);
    }
  });
  child.stderr.resume();
  child.stdin.on('error', () => stop(true));
  child.on('error', () => stop(true));
  child.on('exit', () => stop(true));

  const forget = (doc) => {
    const uri = doc.uri.toString();
    const item = documents.get(uri);
    if (!item) return;
    clearTimeout(item.timer);
    documents.delete(uri);
    collection.delete(doc.uri);
    send({ method: 'textDocument/didClose', params: { textDocument: { uri } } });
  };
  const sync = (doc) => {
    if (!ready || disposed || !eligible(doc) || doc.isClosed) return false;
    const uri = doc.uri.toString();
    const previous = documents.get(uri);
    if (previous?.version === doc.version) return true;
    const text = doc.getText();
    const version = doc.version;
    if (Buffer.byteLength(text, 'utf8') > 256 * 1024) {
      forget(doc);
      return false;
    }
    const payload = previous
      ? { method: 'textDocument/didChange', params: {
        textDocument: { uri, version }, contentChanges: [{ text }],
      } }
      : { method: 'textDocument/didOpen', params: {
        textDocument: { uri, languageId: doc.languageId, version, text },
      } };
    if (!send(payload)) return false;
    clearTimeout(previous?.timer);
    documents.set(uri, { document: doc, version });
    return true;
  };
  const change = (doc) => {
    if (!eligible(doc)) return;
    const item = documents.get(doc.uri.toString());
    collection.delete(doc.uri);
    if (!item) { sync(doc); return; }
    clearTimeout(item.timer);
    item.timer = setTimeout(() => sync(doc), 125);
  };

  ask('initialize', {
    processId: process.pid, rootUri: root?.toString() ?? null,
    capabilities: { textDocument: { publishDiagnostics: { relatedInformation: true, versionSupport: true } } },
  }).then((result) => {
    if (disposed || !active) return;
    if (result?.capabilities?.textDocumentSync !== 1 || !result.capabilities.documentFormattingProvider) {
      stop(true);
      return;
    }
    ready = true;
    send({ method: 'initialized', params: {} });
    events.push(
      vscode.workspace.onDidOpenTextDocument(sync),
      vscode.workspace.onDidChangeTextDocument(({ document }) => change(document)),
      vscode.workspace.onDidSaveTextDocument((doc) => {
        if (sync(doc)) publish(documents.get(doc.uri.toString()));
      }),
      vscode.workspace.onDidCloseTextDocument(forget),
      vscode.workspace.onDidChangeConfiguration((event) => {
        if (event.affectsConfiguration('azra')) for (const item of documents.values()) publish(item);
      }),
      vscode.languages.registerDocumentFormattingEditProvider(selector, {
        async provideDocumentFormattingEdits(doc, options, token) {
          if (!sync(doc)) return [];
          const version = doc.version;
          try {
            const edits = await ask('textDocument/formatting', { textDocument: { uri: doc.uri.toString() }, options });
            if (token?.isCancellationRequested || version !== doc.version || disposed || doc.isClosed) return [];
            return Array.isArray(edits) ? edits.map(edit => vscode.TextEdit.replace(range(edit.range), edit.newText)) : [];
          } catch { return []; }
        },
      }),
    );
    for (const doc of vscode.workspace.textDocuments) sync(doc);
  }).catch(() => stop(true));
  return { stop: () => stop(false), dispose: () => { stop(false); } };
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

  if (process.platform === 'win32' && vscode.workspace.getConfiguration('azra').get('nativeLanguageServer', false)) {
    const fallback = () => {
      if (!active) return;
      vscode.window.showWarningMessage('Azravibe native editor server unavailable. Using the existing diagnostics.');
      registerSavedFileDiagnostics(context, executable);
    };
    const configured = executable();
    execFile(configured, ['--help'], { timeout: 5000, windowsHide: true, maxBuffer: 64 * 1024 }, (error, stdout) => {
      if (!active) return;
      if (error || !stdout.includes('Azravibe native Windows') ||
          !stdout.includes('Experimental: azra lsp') || !stdout.includes('formatting and syntax checks')) {
        fallback();
        return;
      }
      client = startNativeEditor(configured, fallback);
      if (client) context.subscriptions.push(client);
    });
    return;
  }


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
  const previous = client;
  client = undefined;
  return previous?.stop();
}

module.exports = { activate, deactivate };
