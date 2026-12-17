// Exercise the compiler as a real editor would, using byte-framed UTF-8 stdio.
'use strict';
const assert = require('node:assert/strict');
const { spawn, spawnSync } = require('node:child_process');
const path = require('node:path');
const { mkdtempSync, mkdirSync, rmSync, writeFileSync } = require('node:fs');
const { pathToFileURL, fileURLToPath } = require('node:url');
const { tmpdir } = require('node:os');

const compiler = path.resolve(process.argv[2]);
function frame(message) {
  const body = Buffer.from(JSON.stringify({ jsonrpc: '2.0', ...message }));
  return Buffer.concat([Buffer.from('Content-Length: ' + body.length + '\r\n\r\n'), body]);
}

const uri = 'file:///C:/project/%E6%97%A5%E6%9C%AC.vibe';
const textDocument = { uri, languageId: 'vibe', version: 1, text: 'say "café 🌸"  ' };
const formatParams = { textDocument: { uri }, options: { tabSize: 4, insertSpaces: true } };
const requests = Buffer.concat([
  frame({ id: 0, method: 'textDocument/formatting', params: formatParams }),
  frame({ id: 1, method: 'initialize', params: { capabilities: {} } }),
  frame({ method: 'initialized', params: {} }),
  frame({ method: 'textDocument/didOpen', params: { textDocument } }),
  frame({ id: '🌸', method: 'textDocument/formatting', params: formatParams }),
  frame({ method: 'textDocument/didChange', params: {
    textDocument: { uri, version: 2 }, contentChanges: [{ text: 'say "changed"\n' }],
  } }),
  frame({ id: 3, method: 'textDocument/formatting', params: formatParams }),
  frame({ method: 'textDocument/didChange', params: {
    textDocument: { uri, version: 3 }, contentChanges: [{ text: 'note: test\r\nsay "café 🌸' }],
  } }),
  frame({ method: 'textDocument/didChange', params: {
    textDocument: { uri, version: 2 }, contentChanges: [{ text: 'say "stale"' }],
  } }),
  frame({ method: 'textDocument/didChange', params: {
    textDocument: { uri, version: 4 }, contentChanges: [{ text: 'say "fixed"\r\n' }],
  } }),
  frame({ method: 'textDocument/didChange', params: {
    textDocument: { uri, version: 5 }, contentChanges: [{ text: 'if 1 equals 1:\n' }],
  } }),
  frame({ method: 'textDocument/didClose', params: { textDocument: { uri } } }),
  frame({ id: 4, method: 'textDocument/formatting', params: formatParams }),
  frame({ id: 5, method: 'not/a/method' }),
  frame({ id: 6, method: 'shutdown' }),
  frame({ method: 'exit' }),
]);

function parseMessages(buffer) {
  const messages = [];
  let bytes = buffer;
  while (bytes.length > 0) {
    const boundary = bytes.indexOf('\r\n\r\n');
    assert.ok(boundary >= 0, 'unframed stdout: ' + bytes);
    const header = /^Content-Length: (\d+)$/.exec(bytes.subarray(0, boundary).toString('ascii'));
    assert.ok(header, 'wrong header: ' + bytes);
    const start = boundary + 4;
    const end = start + Number(header[1]);
    assert.ok(end <= bytes.length, 'truncated UTF-8 body');
    const message = JSON.parse(bytes.subarray(start, end).toString('utf8'));
    assert.equal(message.jsonrpc, '2.0');
    messages.push(message);
    bytes = bytes.subarray(end);
  }
  return messages;
}

async function exchange() {
  const child = spawn(compiler, ['lsp'], { stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
  const timer = setTimeout(() => child.kill(), 20000);
  const output = [], errors = [];
  child.stdout.on('data', chunk => output.push(chunk));
  child.stderr.on('data', chunk => errors.push(chunk));
  child.stdin.on('error', () => {}); // The exit status and responses expose early termination.
  const closed = new Promise((resolve, reject) => {
    child.once('error', reject);
    child.once('close', (code, signal) => resolve({ code, signal }));
  });
  try {
    child.stdin.write(requests.subarray(0, 17));
    await new Promise(resolve => setTimeout(resolve, 30));
    child.stdin.end(requests.subarray(17));
    const { code, signal } = await closed;
    assert.equal(code, 0, 'server failed (' + signal + '): ' + Buffer.concat(errors) + Buffer.concat(output));
    assert.equal(Buffer.concat(errors).length, 0);
  } finally {
    clearTimeout(timer);
  }
  const outputMessages = parseMessages(Buffer.concat(output));
  const diagnostics = outputMessages.filter(m => m.method === 'textDocument/publishDiagnostics').map(m => m.params);
  const messages = outputMessages.filter(m => m.method !== 'textDocument/publishDiagnostics');
  assert.deepEqual(messages.map(m => m.id), [0, 1, '🌸', 3, 4, 5, 6], JSON.stringify(messages));
  for (const message of messages) assert.equal(message.jsonrpc, '2.0');
  assert.equal(messages[0].error.code, -32002);
  assert.deepEqual(messages[1].result.capabilities, { textDocumentSync: 1, documentFormattingProvider: true });
  assert.deepEqual(messages[2].result, [{
    range: { start: { line: 0, character: 0 }, end: { line: 0, character: textDocument.text.length } },
    newText: 'say "café 🌸"\n',
  }]);
  assert.deepEqual(messages[3].result, []);
  assert.equal(messages[4].error.code, -32602);
  assert.equal(messages[5].error.code, -32601);
  assert.equal(messages[6].result, null);
  assert.deepEqual(diagnostics.map(d => d.version), [1, 2, 3, 4, 5, undefined], JSON.stringify(diagnostics));
  assert.ok(diagnostics.every(d => d.uri === uri));
  for (const index of [0, 1, 3, 5]) assert.deepEqual(diagnostics[index].diagnostics, []);
  assert.deepEqual(diagnostics[2].diagnostics, [{
    range: { start: { line: 1, character: 0 }, end: { line: 1, character: 'say "café 🌸'.length } },
    source: 'Azravibe', severity: 1, message: 'unterminated string',
  }]);
  assert.equal(diagnostics[4].diagnostics[0].range.start.line, 0);
  assert.match(diagnostics[4].diagnostics[0].message, /expected an indented block/);

  const premature = spawnSync(compiler, ['lsp'], { input: frame({ method: 'exit' }), timeout: 5000, windowsHide: true });
  assert.equal(premature.status, 1);
  assert.equal(premature.stdout.length, 0);
  const help = spawnSync(compiler, ['--help'], { encoding: 'utf8', timeout: 5000, windowsHide: true });
  assert.equal(help.status, 0);
  assert.match(help.stdout, /Experimental: azra lsp/);
  // Do not enable the optional VS Code client until server diagnostics exist.
  assert.doesNotMatch(help.stdout, /^\s*(?:azravibe|azra)(?:\.exe)?\s+lsp(?:\s|$)/mi);
  const tooLarge = spawnSync(compiler, ['lsp'], {
    input: 'Content-Length: 2097153\r\n\r\n', timeout: 5000, windowsHide: true,
  });
  assert.equal(tooLarge.status, 0);
  assert.equal(tooLarge.stdout.length, 0);
  console.log('Native LSP: framing, lifecycle, in-memory edits, UTF-8, UTF-16 positions, and versioned syntax diagnostics passed.');
}
function checkImports() {
  const scratch = mkdtempSync(path.join(tmpdir(), 'Azravibe LSP imports '));
  try {
    const project = path.join(scratch, 'workspace');
    mkdirSync(project);
    const nested = path.join(project, 'folder # 日本');
    mkdirSync(nested);
    const main = pathToFileURL(path.join(project, 'main.vibe')).href;
    const child = path.join(nested, 'helper 🌸.vibe');
    const childUri = pathToFileURL(child).href;
    writeFileSync(path.join(project, 'middle.vibe'), 'use "folder # 日本/helper 🌸.vibe"\r\n');
    writeFileSync(child, '\uFEFFnote: child\r\nsay "oops 🌸');
    writeFileSync(path.join(scratch, 'outside.vibe'), 'say "blocked');
    const text = 'use "middle.vibe"\nsay "main"\n';
    const open = (uri, text) => frame({ method: 'textDocument/didOpen', params: { textDocument: {
      uri, languageId: 'vibe', version: 1, text,
    } } });
    const change = (uri, version, text) => frame({ method: 'textDocument/didChange', params: {
      textDocument: { uri, version }, contentChanges: [{ text }],
    } });
    const form = Buffer.concat([
      frame({ id: 1, method: 'initialize', params: { rootUri: pathToFileURL(project).href, capabilities: {} } }),
      frame({ method: 'initialized', params: {} }),
      open(main, text),
      open(childUri, 'use "../main.vibe"\nsay "fixed in memory"\n'),
      change(main, 2, text),
      change(main, 3, 'use "missing.vibe"\n'),
      change(main, 4, 'use "../outside.vibe"\n'),
      change(main, 5, 'use "//server/share/unreachable.vibe"\n'),
      frame({ id: 2, method: 'shutdown' }),
      frame({ method: 'exit' }),
    ]);
    const result = spawnSync(compiler, ['lsp'], { input: form, timeout: 15000, windowsHide: true });
    assert.equal(result.status, 0, String(result.stderr) + String(result.stdout));
    const reports = parseMessages(result.stdout).filter(m => m.method === 'textDocument/publishDiagnostics')
      .map(m => m.params).filter(d => d.uri === main);
    assert.deepEqual(reports.map(d => d.version), [1, 2, 3, 4, 5], JSON.stringify(reports));
    const [first] = reports[0].diagnostics;
    assert.match(first.message, /imported module: middle\.vibe/);
    const related = first.relatedInformation[0];
    assert.equal(fileURLToPath(related.location.uri), child);
    assert.equal(related.location.range.start.line, 1);
    assert.equal(related.location.range.end.character, 'say "oops 🌸'.length);
    assert.equal(related.message, 'unterminated string');
    assert.deepEqual(reports[1].diagnostics, [], JSON.stringify(reports[1]));
    assert.match(reports[2].diagnostics[0].message, /module not found or unreadable: missing\.vibe/);
    assert.deepEqual(reports[3].diagnostics, []);
    assert.deepEqual(reports[4].diagnostics, []);
    console.log('Native LSP: nested Unicode imports, unsaved child override, cycles, missing imports, and workspace boundaries passed.');
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}
exchange().then(checkImports).catch(error => { console.error(error); process.exitCode = 1; });
