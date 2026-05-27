;;; Compile src/core.fnl -> FennelInWoW/Core.lua with the pinned compiler.
;;; Run via the Taskfile: `task compile`.

(local fennel (dofile :vendor/fennel.lua))

(fn slurp [path]
  (with-open [f (assert (io.open path :r))]
    (f:read :*a)))

(fn spit [path content]
  (with-open [f (assert (io.open path :w))]
    (f:write content)))

(local header
  (.. "-- FennelInWoW/Core.lua -- GENERATED from src/core.fnl by `task compile`.\n"
      "-- DO NOT EDIT; change the Fennel source and rebuild instead.\n\n"))

(local compiled (fennel.compileString (slurp :src/core.fnl) {:filename "src/core.fnl"}))
(spit "FennelInWoW/Core.lua" (.. header compiled))
(print "compiled src/core.fnl -> FennelInWoW/Core.lua")
