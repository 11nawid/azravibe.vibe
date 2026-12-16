const vscode = require('vscode');
const { execFile } = require('node:child_process');
const { dirname } = require('node:path');

let client;
let active = false;

function activate(context) {
  active = true;
  const executable = () => vscode.workspace
    .getConfiguration('azra')
    .get('executable', 'azra');

  context.subscriptions.push(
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
    return;
  }

  const configured = executable();
  execFile(configured, ['--help'], { timeout: 5000, windowsHide: true }, (error, stdout) => {
    if (!active || error || !/^\s*(?:azravibe|azra)(?:\.exe)?\s+lsp(?:\s|$)/mi.test(stdout)) return;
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
      vscode.window.showWarningMessage('Could not start the Azravibe language server: ' + error.message);
    });
  });
}

function deactivate() {
  active = false;
  return client ? client.stop() : undefined;
}

module.exports = { activate, deactivate };
