'use strict';
const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const fs = require('node:fs');
const { tmpdir } = require('node:os');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const vm = require('node:vm');

const compiler = path.resolve(process.argv[2]);
const source = fs.readFileSync(path.join(__dirname, '../editors/vscode/extension.js'), 'utf8');
const folder = fs.mkdtempSync(path.join(tmpdir(), 'Azravibe native client '));
const file = path.join(folder, 'editor.vibe');
const fileURL = { scheme: 'file', fsPath: file, toString: () => pathToFileURL(file).href };
const rootURL = { scheme: 'file', fsPath: folder, toString: () => pathToFileURL(folder).href };
fs.writeFileSync(file, 'say 42\n');

async function until(label, read) {
  for (let count = 0; count < 100; count++) {
    const value = await read();
    if (value) return value;
    await new Promise(resolve => setTimeout(resolve, 40));
  }
  throw new Error('Timed out waiting for ' + label);
}

async function trial(startFailure) {
  const events = {};
  const subscribe = name => fn => { events[name] = fn; return { dispose() { delete events[name]; } }; };
  const context = { subscriptions: [] };
  const exeArgs = [];
  let warnings = 0;
  let processes = 0;
  let entries = [];
  let formatter;
  let buffer = 'say 42\n';
  const doc = { uri: fileURL, fileName: file, languageId: 'vibe', version: 1, isDirty: false, lineCount: 3,
    getText: () => buffer, lineAt: (line) => ({ range: { line } }) };
  const vscode = {
    workspace: {
      isTrusted: true,
      getConfiguration: () => ({ get: (key, fallback) =>
        key === 'nativeLanguageServer' ? true : key === 'executable' ? compiler : fallback }),
      textDocuments: [doc], workspaceFolders: [{ uri: rootURL }],
      onDidOpenTextDocument: subscribe('open'), onDidCloseTextDocument: subscribe('close'),
      onDidChangeTextDocument: subscribe('change'), onDidSaveTextDocument: subscribe('save'),
      onDidChangeConfiguration: subscribe('config'),
    },
    window: {
      activeTextEditor: { document: doc }, onDidChangeActiveTextEditor: subscribe('active'),
      showWarningMessage: () => { warnings++; },
    },
    commands: { registerCommand: () => ({ dispose() {} }) },
    languages: {
      createDiagnosticCollection: () => ({
        set: (_uri, data) => { entries = data; }, delete: () => { entries = []; },
        clear: () => { entries = []; }, dispose: () => { entries = []; },
      }),
      registerDocumentFormattingEditProvider: (_selector, provider) => {
        formatter = provider;
        return { dispose() { formatter = undefined; } };
      },
    },
    Range: class {
      constructor(startLine, startCharacter, endLine, endCharacter) {
        this.start = { line: startLine, character: startCharacter };
        this.end = { line: endLine, character: endCharacter };
      }
    },
    TextEdit: { replace: (range, newText) => ({ range, newText }) },
    DiagnosticSeverity: { Error: 0 },
    Diagnostic: class { constructor(range, message) { Object.assign(this, { range, message }); } },
  };
  const module = { exports: {} };
  const load = name => {
    if (name === 'vscode') return vscode;
    if (name !== 'node:child_process') return require(name);
    return {
      execFile: (program, args, opts, done) => {
        exeArgs.push(args[0]);
        return childProcess.execFile(program, args, opts, done);
      },
      spawn: (program, args, options) => {
        processes++;
        return childProcess.spawn(startFailure ? path.join(folder, 'absent.exe') : program, args, options);
      },
    };
  };
  vm.runInNewContext(source, { require: load, module, process, Buffer, setTimeout, clearTimeout });
  module.exports.activate(context);
  try {
    if (startFailure) {
      await until('fallback check', () => exeArgs.includes('check'));
      assert.equal(warnings, 1);
      assert.equal(processes, 1);
      assert.equal(formatter, undefined);
      return;
    }
    await until('native formatter registration', () => formatter);
    doc.isDirty = true;
    buffer = 'say "unfinished 🌸';
    doc.version++;
    events.change({ document: doc });
    const issue = await until('unsaved native syntax error', () => entries[0]);
    assert.match(issue.message, /unterminated string/);
    assert.equal(issue.range.end.character, buffer.length);
    buffer = 'say 42  ';
    doc.version++;
    events.change({ document: doc });
    const formatted = await formatter.provideDocumentFormattingEdits(doc, { tabSize: 4, insertSpaces: true }, {});
    assert.equal(formatted[0].newText, 'say 42\n');
    await until('syntax error to clear', () => !entries.length);
    assert.equal(fs.readFileSync(file, 'utf8'), 'say 42\n');
    assert.deepEqual(exeArgs, ['--help']);
    assert.equal(processes, 1);
    assert.equal(warnings, 0);
  } finally {
    await module.exports.deactivate();
    for (const entry of context.subscriptions) entry.dispose();
  }
}

(async () => {
  try {
    await trial(false);
    await trial(true);
    console.log('VS Code opt-in: one native process, unsaved diagnostics, formatting, and fallback passed.');
  } finally {
    fs.unlinkSync(file);
    fs.rmdirSync(folder);
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
