'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vscode = require('vscode');

async function until(label, poll) {
  for (let i = 0; i < 150; i++) {
    const result = await poll();
    if (result) return result;
    await new Promise(resolve => setTimeout(resolve, 75));
  }
  throw new Error('Timed out waiting for ' + label);
}

exports.run = async () => {
  const root = vscode.workspace.workspaceFolders[0].uri;
  const marker = path.join(root.fsPath, 'editor-test-result.json');
  const read = name => vscode.Uri.joinPath(root, name);
  const parent = read('main.vibe');
  const child = read('helper 🌸.vibe');
  try {
    assert.equal(vscode.workspace.isTrusted, true);
    assert.equal(vscode.workspace.getConfiguration('azra').get('nativeLanguageServer'), true);
    const extension = vscode.extensions.getExtension('azravibe.azra-vibe');
    assert.ok(extension);
    assert.equal(extension.packageJSON.version, '0.1.5');
    const main = await vscode.workspace.openTextDocument(parent);
    await vscode.window.showTextDocument(main);
    await extension.activate();
    const issue = await until('a nested native diagnostic', () =>
      vscode.languages.getDiagnostics(parent).find(d => d.relatedInformation?.length));
    assert.equal(issue.relatedInformation[0].location.uri.fsPath, child.fsPath);
    assert.equal(issue.relatedInformation[0].location.range.start.line, 1);
    const editedChild = await vscode.workspace.openTextDocument(child);
    await vscode.window.showTextDocument(editedChild);
    const edit = new vscode.WorkspaceEdit();
    edit.replace(child, editedChild.lineAt(1).range, 'say "fixed 🌸"');
    edit.insert(parent, main.lineAt(1).range.end, ' ');
    assert.equal(await vscode.workspace.applyEdit(edit), true);
    await until('import and child errors to clear', () =>
      !vscode.languages.getDiagnostics(parent).length && !vscode.languages.getDiagnostics(child).length);
    assert.match(fs.readFileSync(child.fsPath, 'utf8'), /say "unfinished/);
    const formatted = await until('native formatting edits', async () => {
      const edits = await vscode.commands.executeCommand('vscode.executeFormatDocumentProvider', parent, {
        tabSize: 4, insertSpaces: true,
      });
      return edits?.length && edits;
    });
    const formatEdit = new vscode.WorkspaceEdit();
    formatEdit.set(parent, formatted);
    assert.equal(await vscode.workspace.applyEdit(formatEdit), true);
    assert.equal(main.getText(), 'use "helper 🌸.vibe"\nsay "main"\n');
    assert.match(fs.readFileSync(parent.fsPath, 'utf8'), /say "main"  /);
    fs.writeFileSync(marker, JSON.stringify({ success: true, extension: extension.packageJSON.version }), 'utf8');
  } catch (error) {
    fs.writeFileSync(marker, JSON.stringify({ success: false, error: String(error?.stack || error) }), 'utf8');
    throw error;
  }
};
