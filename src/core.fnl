;;; FennelInWoW -- a live Fennel REPL inside World of Warcraft.
;;;
;;;   /fnl (.. "Hello, " (UnitName "player"))
;;;   /fnl (local greet (fn [who] (.. "Hi, " who)))
;;;   /fnl (greet "Асть")
;;;
;;; Each /fnl line is compiled and run against WoW's globals; top-level locals,
;;; functions and the *1/*2/*3 result history persist from one command to the
;;; next.
;;;
;;; WoW runs Lua 5.1, which cannot `coroutine.yield` across the `pcall` inside
;;; Fennel's blocking REPL read-loop: a yielding readChunk fails instantly there,
;;; the loop's error path re-enters itself forever, and WoW's watchdog kills it
;;; with "script ran too long". So rather than drive `fennel.repl` in a coroutine
;;; we reproduce its per-form pipeline by hand -- compile against a persistent
;;; scope, splice the repl-locals in and out, load, and call -- with no coroutine
;;; and no yield. (LuaJIT *can* yield across pcall, which is why the luajit test
;;; harness never caught this; the real client could not.)
;;;
;;; This file is the SOURCE. It is compiled to FennelInWoW/Core.lua by the
;;; build (see Taskfile.yml / build/compile.fnl); WoW loads the .lua.

(local (ADDON ns) ...)
(local fennel (and ns ns.fennel))

;; Chat output and the REPL transcript colours.
(local CHAT DEFAULT_CHAT_FRAME)
(local PROMPT "|cff7fbfff")   ; echoed input
(local RESULT "|cff9fe88a")   ; returned values
(local FAIL "|cffff6b6b")     ; compile / runtime errors
(local PINPOINT "|cffffd200") ; bad-token highlight inside compile errors
(local RESET "|r")

(fn emit [text]
  (CHAT:AddMessage text))

;; Capture a call's results as (count, table) -- Lua 5.1 has no table.pack, and
;; we need the count to print trailing/embedded nils and multiple values faithfully.
(fn pack [...]
  (values (select "#" ...) [...]))

;; Confirm the client can actually compile+load Lua before wiring up /fnl.
;; Fennel needs WoW to expose string-loading primitives (loadstring/setfenv),
;; which Classic clients like TBC Anniversary do. If that ever changes, say so
;; clearly here rather than leaving the player with a silently broken command.
(fn boot? []
  (if (not fennel)
      (do
        (print (.. FAIL "FennelInWoW:" RESET " Fennel compiler failed to load."))
        false)
      (let [(ok value) (pcall fennel.eval "(+ 1 1)")]
        (if (and ok (= value 2))
            true
            (do
              (emit (.. FAIL "FennelInWoW: this client cannot evaluate Fennel." RESET))
              (emit (.. FAIL "  " (tostring value) RESET))
              false)))))

(when (boot?)
  ;; Evaluate against WoW's real globals. `___replLocals___` holds top-level
  ;; locals and the *1/*2/*3 history so they survive between /fnl commands.
  (local env _G)
  (tset env :___replLocals___ {})

  ;; One long-lived compiler scope keeps locals' manglings stable across forms.
  (local scope (fennel.scope))
  ;; *1/*2/*3 aren't valid Lua identifiers; map them to _1/_2/_3 like fennel.repl.
  (each [i star (ipairs ["*1" "*2" "*3"])]
    (let [mangled (.. "_" i)]
      (tset scope.manglings star mangled)
      (tset scope.unmanglings mangled star)))

  ;; Reproduce fennel.repl's splice_save_locals: read the existing repl-locals in
  ;; at the top of the chunk, then write this form's locals back out just before
  ;; its `return`, so definitions persist into the next /fnl.
  (fn save-line [name]
    (string.format "local %s = ___replLocals___[%q]"
                   (or (. scope.manglings name) name) name))
  (fn bind-line [raw mangled]
    (string.format "___replLocals___[%q] = %s" raw mangled))
  (fn splice-save-locals [lua-source]
    (let [saves (icollect [name (pairs env.___replLocals___)] (save-line name))
          binds (icollect [raw mangled (pairs scope.manglings)]
                  (when (and (. scope.symmeta raw) (not (. scope.gensyms mangled)))
                    (bind-line raw mangled)))
          gap (if (string.find lua-source "\n") "\n" " ")
          prefix (if (next saves) (.. (table.concat saves " ") gap) "")
          (body ret) (string.match lua-source "^(.*)[\n ](return .*)$")]
      (if (and body (next binds))
          (.. prefix body gap (table.concat binds " ") gap ret)
          (.. prefix lua-source))))

  ;; allowedGlobals = every name currently global, so the compiler reports typos
  ;; ("unknown identifier") while still allowing the whole WoW API and anything
  ;; defined this session with (global ...).
  (fn allowed-globals []
    (icollect [k (pairs env)] (when (= (type k) :string) k)))

  ;; Push a value onto the *1/*2/*3 history (most-recent first), as the repl does.
  (fn remember [value]
    (let [r env.___replLocals___]
      (tset r "*3" (. r "*2"))
      (tset r "*2" (. r "*1"))
      (tset r "*1" value)))

  ;; Compile + run one line, returning {:text ... :err bool}. Compile errors are
  ;; pinpointed with WoW colour codes (Fennel's default ANSI escapes are gibberish
  ;; in chat); the `@fnl` chunk name keeps runtime errors short.
  (fn evaluate-source [source]
    (case (pcall fennel.compile-string source
                 {:scope scope
                  :allowedGlobals (allowed-globals)
                  :filename "fnl"
                  :error-pinpoint [PINPOINT RESET]})
      (false msg) {:text (.. "Compile error: " (tostring msg)) :err true}
      (true lua-source)
      (let [chunk (fennel.load-code (splice-save-locals lua-source) env "@fnl")
            (n vals) (pack (pcall chunk))]
        (if (not (. vals 1))
            {:text (.. "Runtime error: " (tostring (. vals 2))) :err true}
            (do
              (remember (. vals 2))
              {:text (table.concat (fcollect [i 2 n] (fennel.view (. vals i))) "  ")
               :err false})))))

  (fn blank? [text]
    (or (not text) (not= nil (string.find text "^%s*$"))))

  (fn print-result [result]
    (when (and result result.text (not= result.text ""))
      (let [color (if result.err FAIL RESULT)]
        (each [line (string.gmatch result.text "[^\n]+")]
          (emit (.. color line RESET))))))

  (fn evaluate [source]
    (if (blank? source)
        (emit (.. PROMPT "/fnl" RESET " <fennel code> -- e.g. "
                  PROMPT "(.. \"Hi, \" (UnitName \"player\"))" RESET))
        (do
          (emit (.. PROMPT ">> " RESET source))
          (print-result (evaluate-source source)))))

  (global SLASH_FENNEL1 "/fnl")
  (global SLASH_FENNEL2 "/fennel")
  (tset SlashCmdList "FENNEL" evaluate)

  (emit (string.format
          "|cff9fe88aFennelInWoW|r loaded -- Fennel %s. Type |cff7fbfff/fnl <code>|r."
          (or fennel.version "?"))))
