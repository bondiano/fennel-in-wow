# FennelInWoW

A live [Fennel](https://fennel-lang.org/) REPL inside World of Warcraft. Fennel
is a Lisp that compiles to Lua, and WoW addons _are_ Lua -- so the whole compiler
ships inside the addon and `/fnl` compiles and runs your code in-game.

```
/fnl (.. "Hello, " (UnitName "player"))
;; "Hello, Лютоволк"

/fnl (local greet (fn [who] (.. "Hi, " who)))
/fnl (greet "Асть")
;; "Hi, Асть"

/fnl (let [(hp max) (values (UnitHealth "player") (UnitHealthMax "player"))] (/ hp max))
;; 0.78056603773585
```

Each `/fnl` line is fed to a single, long-lived REPL, so `local`s, functions and
the `*1` / `*2` / `*3` result history **persist from one command to the next**.
You have the full WoW API available as globals, plus Fennel's macros (`->`,
`when`, `match`, ...).

The addon itself is written in Fennel (`src/`) and compiled to Lua by a small
Fennel build (`build/`) driven by a [Taskfile](https://taskfile.dev/).

## Build

Requires `fennel`, `luajit`, and [`task`](https://taskfile.dev/). The Fennel
compiler is vendored, so the build is offline and version-pinned.

```sh
task build      # compile src/*.fnl -> FennelInWoW/*.lua
task test       # build, then run the WoW-sandbox end-to-end test
task install    # symlink the addon into the WoW AddOns folder
task            # == task build
task clean      # remove generated Lua
task vendor     # re-download the pinned Fennel compiler into vendor/
```

## Install

Targets **TBC Anniversary** (Interface `20505`). `task install` links the addon
into the client:

```
/Applications/World of Warcraft/_anniversary_/Interface/AddOns/FennelInWoW
  -> ~/workspace/fennel-in-wow/FennelInWoW   (symlink)
```

Enable **FennelInWoW** on the character-select AddOns screen and reload.
Commands: `/fnl` (alias `/fennel`).

> If the addon does not appear in the list, your client isn't following the
> symlink -- copy the folder in instead:
> `cp -R FennelInWoW "/Applications/World of Warcraft/_anniversary_/Interface/AddOns/"`

## Layout

```
src/
  core.fnl           the /fnl slash command + REPL driver  -> Core.lua
  shim.fnl           the WoW require/package/os.getenv shim -> prologue of Libs/fennel.lua
build/
  compile.fnl        src/core.fnl  -> FennelInWoW/Core.lua
  embed.fnl          shim + vendored compiler -> FennelInWoW/Libs/fennel.lua
vendor/
  fennel.lua         pinned upstream Fennel 1.6.1 (build-time AND shipped compiler)
FennelInWoW/          the shippable addon (loaded by WoW)
  FennelInWoW.toc
  Core.lua           GENERATED from src/core.fnl
  Libs/fennel.lua    GENERATED (shim + compiler + epilogue)
test/
  run.lua            WoW-sandbox end-to-end test
Taskfile.yml
```

## How it works

* **`task embed`** compiles `src/shim.fnl` and prepends it to the vendored
  compiler. WoW's Lua sandbox has no `require`/`package` and no `os.getenv`,
  all of which the bundle expects; the shim supplies _local_ stand-ins (so it
  never touches WoW's shared globals) and the build splices an epilogue that
  publishes the module onto the addon's shared table -- WoW discards a chunk's
  `return`, so `Core.lua` couldn't otherwise reach it.

* **`task compile`** turns `src/core.fnl` into `Core.lua`. Rather than run
  `fennel.repl`'s blocking read-loop, every `/fnl` compiles its line against a
  long-lived scope, splices the REPL locals in and out of the chunk, loads it
  and calls it -- the same per-form pipeline the REPL uses, but with **no
  coroutine and no `yield`**. WoW is Lua 5.1, which cannot `yield` across the
  `pcall` inside that read-loop; doing so spins forever and trips WoW's
  "script ran too long" watchdog. (LuaJIT *can* yield across `pcall`, so the
  luajit test harness never caught it.) Locals, functions and the `*1`/`*2`/`*3`
  history persist via `___replLocals___` on `env = _G`; compile-error tokens are
  highlighted with WoW colour codes instead of ANSI escapes.

Both build steps compile with the **vendored** compiler (not whatever `fennel`
is on your `PATH`), so the build-time compiler and the shipped runtime are the
same version. A startup smoke-test (`(+ 1 1)`) confirms the client can actually
compile and load Lua; if not, `/fnl` reports it instead of failing silently.

> **Taint:** code you run via `/fnl` executes as tainted (it came through
> `loadstring`), so protected actions (casting, moving action buttons, ...) are
> blocked in combat. Inspecting state and defining helpers is unaffected.

## Tests

`test/run.lua` rebuilds a WoW-like Lua 5.1 sandbox (no `io`/`package`/`require`/
`os.getenv`, but with `loadstring`/`setfenv`), loads the **generated** addon
exactly as WoW would, and drives the examples above plus history, a macro, and
error paths. Run with **luajit** (Lua 5.1 semantics, like WoW):

```sh
task test          # or: luajit test/run.lua
```

## Upgrading Fennel

```sh
# bump FENNEL_VERSION in Taskfile.yml, then:
task vendor        # re-download vendor/fennel.lua
task build test    # rebuild and re-validate in the sandbox
```
