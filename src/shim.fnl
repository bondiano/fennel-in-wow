;;; FennelInWoW embedding shim.
;;;
;;; World of Warcraft's Lua sandbox provides no `require`/`package` and no
;;; `os.getenv`, all of which the bundled Fennel compiler expects. This file is
;;; compiled to Lua and PREPENDED to the vendored compiler (see build/embed.fnl)
;;; so the rest of the file resolves these names as upvalues rather than
;;; polluting WoW's shared global namespace.

(local package (or package {}))
(set package.preload (or package.preload {}))
(set package.loaded (or package.loaded {}))
;; The bundle does an unguarded `table.insert(package.searchers, ...)` at load.
(set package.searchers (or package.searchers {}))
(set package.path (or package.path ""))

(local require
  (fn [name]
    (let [cached (. package.loaded name)]
      (if (not= cached nil)
          cached
          (let [loader (. package.preload name)]
            (when (not loader)
              (error (.. "module '" (tostring name) "' not found") 2))
            (let [result (loader name)
                  result (if (= result nil) true result)]
              (tset package.loaded name result)
              result))))))

;; The REPL probes $TERM to decide whether to use readline; WoW has no getenv.
(local os
  (setmetatable
    {:getenv (or (and os os.getenv) (fn [] nil))}
    {:__index os}))
