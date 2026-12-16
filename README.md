<div align="center">

<img src="docs/assets/logo.svg" alt="Azravibe logo" width="112" height="112" />

# Azravibe <code>.vibe</code>

**A plain-English programming language with zero brackets — for games, apps, web servers and scripts.**

[![CI](https://github.com/11nawid/azravibe.vibe/actions/workflows/ci.yml/badge.svg)](https://github.com/11nawid/azravibe.vibe/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.0.9-8b5cf6.svg)](Cargo.toml)
[![Website](https://img.shields.io/badge/site-azravibe.com%2Fvibe-4f46e5.svg)](https://azravibe.com/vibe)

**[🌐 Website & Playground](https://azravibe.com/vibe)** · **[⭐ GitHub](https://github.com/11nawid/azravibe.vibe)** · **[📸 Instagram](https://www.instagram.com/1n1.nawid/)**

</div>

---

Azravibe is a general-purpose programming language. Its source files use
the `.vibe` extension, and its command-line tool is called `azra`.

**Try it:** [Download the self-hosted Windows x64 preview](https://github.com/11nawid/azravibe.vibe/releases/tag/v0.0.9-windows-preview.1). No Rust installation is needed. The stable installer is unchanged.

The original interpreter is written in Rust. The self-hosted Windows
compiler is written in Azravibe and can rebuild itself without Rust from
an existing native compiler. Two successive Windows builds matched byte
for byte, and all seven bootstrap tests passed. See the
[Windows self-hosting guide](docs/native_bootstrap_verification.md) for the
verified workflow. The original Rust tools are still available.

**A `.vibe` file is Azravibe source code** — open it in any text editor, run it with
`azra run your-file.vibe`, or try it instantly in the
[online playground](https://azravibe.com/playground).

**Azravibe works in two ways:**

1. **On its own**, outside Studio — to build apps, web servers, command-line
   tools and automation scripts.
2. **Inside Azravibe Studio and Player** — as a safe, plain-English scripting
   language instead of Luau, so game makers write game logic in the same easy
   English they learned in Azravibe.

## The three core products

1. **Azravibe (`.vibe`) — the programming language (available now):** An all-rounder,
   plain-English language with zero brackets. Easy enough for a beginner making
   their first game. Powerful enough to build real standalone software — and to
   compile itself.
2. **Azravibe Studio — the 3D game creator (Coming Soon):** A 100% free,
   open-source, offline 3D game creator built in **100% Pure Rust** — an
   open-source alternative to Roblox Studio. Games use Azravibe (`.vibe`) scripts and
   save as portable `.azraexpe` files. No forced account. No cloud lock-in.
   *In active development.*
3. **Azravibe Player — the game player (Coming Soon):** A lightweight,
   open-source game client built in **100% Pure Rust**. It opens local
   `.azraexpe` game files and lets players host or join community games directly
   from their own device. *In active development.*

> Studio and Player are not released yet. There are no downloads for them today.

## ✨ Why Azravibe?

| | |
|---|---|
| **No brackets** | No `{ }`, `[ ]` or `( )`. A block starts with `:` and four spaces. |
| **Plain English** | `set health to 100`, `give back value`, `when player touches lava_block:` |
| **Tools included** | Helpful built-in tools for games, desktop apps, web servers and scripts — ready out of the box, nothing extra to install. |
| **Runs anywhere** | Run a script, try code in the online playground, or build one fast standalone app file. |
| **Game-ready** | 3D maths, movement helpers and simple game actions are built in from the start. |

## ⚡ 30-second tour

```vibe
note: everything is plain English — no brackets anywhere
set inventory to "sword", "shield", "potion"
make rounded_box as lava_block
set lava_block.color to "red"

define heal with target, amount:
    add amount to target.health
    give back target.health

if first item of inventory equals "sword":
    say "Equipped!", pi, dot of vec3 1, 0, 0 and vec3 0, 1, 0
otherwise:
    warn "Nothing equipped."

when player touches lava_block:
    say "Game over!"
```

```bash
cargo run -- run examples/hello.vibe
```

## 🧭 How Azravibe works, in plain words

```text
You write plain English (.vibe) — zero brackets
        ↓
Azravibe runs it right away, or builds it into one fast standalone app
        ↓
Games · desktop apps · web servers · scripts

Inside Studio & Player, the same Azravibe scripts run your game logic —
plain English instead of Luau.
```

No heavy setup. Write it in English. Run it, or build it into one app file.

## 🚀 Install (one command)

**Windows (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/11nawid/azravibe.vibe/main/install/install.ps1 | iex
```

**Linux / macOS:**

```sh
curl -fsSL https://raw.githubusercontent.com/11nawid/azravibe.vibe/main/install/install.sh | sh
```

The installer adds `azra` to your PATH and sets up VS Code highlighting
automatically. You do not need Rust or any other tools installed first —
everything you need is inside the one file. To update later, run
`azra update` (or just re-run the same installer command).

## 🚀 Build from source

```bash
git clone https://github.com/11nawid/azravibe.vibe.git
cd azravibe.vibe
cargo build --release

cargo run -- run examples/hello.vibe       # run a script
cargo run -- check examples/game_demo.vibe # check for mistakes before you run
cargo run -- repl                          # friendly try-it-now mode
cargo run -- eval 'say "hi from Azravibe"'     # try one line
cargo test                                 # run all tests
```

> The CLI also accepts `azra script.vibe` directly.

<details>
<summary><b>🛠 Everyday commands</b></summary>

| Command | What it does |
|---|---|
| `azra run` / `azra check` / `azra eval` | Run your app, check it for mistakes, or try one line |
| `azra app.vibe` | Run a script directly without typing `run` |
| `azra repl` / bare `azra` | Friendly try-it-now mode (`:help`, `:vars`, `:reset`) |
| `azra init`, `azra pkg ...` | Start a project and add extra tools |
| `azra test [path]` | Run tests written in Azravibe (`test "name":`) |
| `azra fmt [--check]` | Tidy your code to the same neat style |
| `azra serve app.vibe --port 8080` | Run a web server |
| `azra gui-native app.vibe` | Desktop window app (no browser needed) |
| `azra gui app.vibe --port 8080` | Window app in your browser + auto-open |
| `azra build app.vibe --out app.exe` | Build one standalone app file |
| `azra-lsp` | Editor help while you type (VS Code / Neovim support included) |

</details>

## 📖 The language at a glance

<details>
<summary><b>The basics, in plain English</b></summary>

- Blocks: `if`, `otherwise if`, `otherwise`, `repeat`, `for each`, `while`, `define`, `when`, `try`.
  A block starts with `:` and four spaces. There are no brackets anywhere.
- Maths: `+ - * / modulo power`, plus helpful words like `sqrt`, `min of`, `max of` and `clamp`.
- Numbers you may need: `pi` and `e`, and angles in degrees or radians.
- 3D maths for games: `vec3`, `dot of`, `cross of`, `magnitude of`, `normalize`.
- Lists and maps: `set key "k" of m to v`, `item 2 of xs`, `sort`, `reverse`, `clear`.
- Comments: `note:`, `#`, `/* ... */`. You can drop a value into text, like `"HP: {player.health}"`.
- Whole-number division gives a whole number (10 / 4 is 2). Use a decimal, like `4.0`,
  when you need a fraction.

Full reference: [`docs/language.vibe.txt`](docs/language.vibe.txt).
Run the guided course in [`learn/`](learn/) to learn step by step.
</details>

## 🧰 Built-in tools, ready out of the box

You do not need to install anything extra. Azravibe already comes with helpful tools.
Pick what your project needs — here is what each one lets you do:

| What you want to build | Built-in tools that help |
|---|---|
| **Games** | 3D maths (`vec3`), random numbers, smooth movement helpers, shapes, simple physics and game actions |
| **Desktop apps** | Real windows with labels, buttons and text boxes you can click — no browser needed |
| **Web servers & backends** | A web server, sign-in helpers, saved data, background jobs, sending mail and tidy replies |
| **Scripts & everyday tools** | Files and folders, settings, helpful logs, command-line tools and tests |

Use a tool with one line, for example `use "std/math"` or `use "std/http"`.
Tools you install yourself load the same way: `use "package-name/module"`.

## 🌐 Web servers, desktop windows & standalone apps

```vibe
note: examples/server.vibe — a real web server in Azravibe
use "std/http"
use "std/db"

when http request with req:
    if req.path equals "/health":
        send_json with req, 200, "ok"
    otherwise:
        send_text with req, 404, "not found"
```

```bash
azra serve examples/server.vibe --port 8080
azra gui-native examples/native_gui.vibe --title "Azravibe GUI"   # desktop window, no browser
azra gui examples/gui.vibe --port 8080                        # open in the default browser
azra build examples/hello.vibe --name myapp --out myapp.exe   # one standalone app file
```

You write plain English. Azravibe handles the rest:

- `std/nativegui` shows labels, buttons and text boxes in a real desktop
  window, and `when gui event with event:` handles clicks — no browser needed.
- `azra build` packs your app and everything it needs into one fast standalone
  file. People can run it straight away, with nothing else installed.

## 🗺 What comes next

Azravibe grows step by step, with care. Each step adds tested built-in tools,
clear guides and examples you can run. Progress is tracked in
[`CHANGELOG.md`](CHANGELOG.md).

- [x] The core language, try-it-now mode, project tools, editor help, tidy-up tool and online playground
- [x] Web servers, sign-in helpers and simple saved data
- [x] Desktop windows, background jobs, tests and one-file app builder
- [ ] **Azravibe Studio (Coming Soon)** — free offline 3D game creator, 100% Pure Rust
- [ ] **Azravibe Player (Coming Soon)** — small open-source game player for `.azraexpe` files, 100% Pure Rust
- [ ] More built-in tools for games, apps, web servers and scripts — added step by step

## 🤝 Support the developer

If Azravibe helps you, please **star the repo**, share it, open issues, or just say hello.

<p align="center">
  <a href="https://www.instagram.com/1n1.nawid/">
    <img src="https://img.shields.io/badge/Instagram-%401n1.nawid-E1306C?style=for-the-badge&logo=instagram&logoColor=white" alt="Instagram" />
  </a>
</p>

**DM me on Instagram [@1n1.nawid](https://www.instagram.com/1n1.nawid/)** for questions, ideas,
collaboration or to support the project.

## Contributors

- **Nawid** created and maintains Azravibe.
- **ChatGPT and Codex** helped develop, test, and document Azravibe, including the self-hosted Windows compiler.

See [`CONTRIBUTING.md`](CONTRIBUTING.md) to get involved.

## 📄 License

MIT — see [`LICENSE`](LICENSE). Azravibe was first built in Rust, then rewritten in
Azravibe itself. Free and open source for everyone.
