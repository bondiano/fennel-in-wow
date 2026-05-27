#!/usr/bin/env luajit
-- End-to-end test: load the addon the way WoW would and drive `/fnl`.
--
-- WoW runs each addon file as a chunk whose environment is a *restricted*
-- global table (Lua 5.1) and calls it with (addonName, addonTable). We rebuild
-- a comparable sandbox here: it deliberately omits `io`, `package`, `require`,
-- `dofile`, `loadfile` and `os.getenv`, while keeping the things Classic WoW
-- does expose -- crucially `loadstring`/`setfenv`/`getfenv`.
--
-- Run with luajit (Lua 5.1 *API*, like WoW):  luajit test/run.lua
--
-- CAVEAT: luajit is not WoW's PUC Lua 5.1 in one way that bit us -- luajit can
-- `coroutine.yield` across a `pcall`, PUC 5.1 cannot. The old REPL relied on
-- exactly that (it yielded from fennel.repl's readChunk), so this harness was
-- green while the live client looped forever on "script ran too long". The
-- driver no longer uses coroutines, so the gap no longer hides anything here.

assert(setfenv, "run this with luajit (WoW is Lua 5.1); plain lua5.4 lacks setfenv")

-- ── Build the sandbox global table ─────────────────────────────────────────
local G = {}

-- Plain values/functions WoW exposes.
for _, name in ipairs({
  "assert", "error", "pcall", "xpcall", "select", "type", "tostring",
  "tonumber", "pairs", "ipairs", "next", "rawget", "rawset", "rawequal",
  "setmetatable", "getmetatable", "unpack", "print", "_VERSION", "format",
  -- string-loading primitives Classic WoW keeps:
  "loadstring", "load", "setfenv", "getfenv",
}) do
  G[name] = _G[name]
end

-- Standard libraries (read-only use by Fennel); share the real tables.
G.string, G.table, G.math, G.coroutine, G.debug = string, table, math, coroutine, debug

-- WoW's `os` has time/date/clock/difftime but NOT getenv (and no io at all).
G.os = {time = os.time, date = os.date, clock = os.clock, difftime = os.difftime}

-- The sandbox is its own _G (WoW global table is self-referential).
G._G = G

-- ── WoW API stubs used by the examples ─────────────────────────────────────
local player = {name = "Лютоволк", hp = 4137, maxhp = 5300}
function G.UnitName(unit) return unit == "player" and player.name or "Unknown" end
function G.UnitHealth(unit) return player.hp end
function G.UnitHealthMax(unit) return player.maxhp end

-- Capture chat output instead of a real chat frame.
local transcript = {}
G.DEFAULT_CHAT_FRAME = {AddMessage = function(_, msg) transcript[#transcript + 1] = msg end}
G.SlashCmdList = {}

-- ── Load the addon files as WoW would (chunk env = sandbox) ────────────────
local ns = {}

local function loadAddonFile(path)
  local chunk = assert(loadfile(path))   -- harness has full io; the *chunk* won't
  setfenv(chunk, G)
  return chunk("FennelInWoW", ns)
end

loadAddonFile("FennelInWoW/Libs/fennel.lua")
assert(ns.fennel, "fennel.lua did not publish ns.fennel")
loadAddonFile("FennelInWoW/Core.lua")

local fnl = assert(G.SlashCmdList["FENNEL"], "Core.lua did not register /fnl")

-- ── Drive the user's exact examples ────────────────────────────────────────
local inputs = {
  [[(.. "Hello, " (UnitName "player"))]],
  [[(local greet (fn [who] (.. "Hi, " who)))]],
  [[(greet "Асть")]],
  [[(let [(hp max) (values (UnitHealth "player") (UnitHealthMax "player"))] (/ hp max))]],
  -- a couple of extras: history, a macro, and error handling
  [[(* *1 100)]],
  [[(-> [1 2 3 4] (length))]],
  [[(this-symbol-does-not-exist)]],
  [[(error "boom")]],
  -- a failing assert must surface as a plain runtime error, NOT drop into a
  -- nested debug repl (that path needs blocking input and would hang in WoW).
  [[(assert (= 1 2) "one is not two")]],
  -- globals defined this session persist into later commands
  [[(global counter 41)]],
  [[(set _G.counter (+ counter 1))]],
  [[counter]],
  [[(+ 1 2)]],
}

for _, line in ipairs(inputs) do
  fnl(line)
end

-- ── Report ─────────────────────────────────────────────────────────────────
local function strip(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
io.write("\n===== /fnl transcript (color codes stripped) =====\n")
for _, line in ipairs(transcript) do
  io.write(strip(line), "\n")
end
io.write("==================================================\n")
