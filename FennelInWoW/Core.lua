-- FennelInWoW/Core.lua -- GENERATED from src/core.fnl by `task compile`.
-- DO NOT EDIT; change the Fennel source and rebuild instead.

local ADDON, ns = ...
local fennel = (ns and ns.fennel)
local CHAT = DEFAULT_CHAT_FRAME
local PROMPT = "|cff7fbfff"
local RESULT = "|cff9fe88a"
local FAIL = "|cffff6b6b"
local PINPOINT = "|cffffd200"
local RESET = "|r"
local function emit(text)
  return CHAT:AddMessage(text)
end
local function pack(...)
  return select("#", ...), {...}
end
local function boot_3f()
  if not fennel then
    print((FAIL .. "FennelInWoW:" .. RESET .. " Fennel compiler failed to load."))
    return false
  else
    local ok, value = pcall(fennel.eval, "(+ 1 1)")
    if (ok and (value == 2)) then
      return true
    else
      emit((FAIL .. "FennelInWoW: this client cannot evaluate Fennel." .. RESET))
      emit((FAIL .. "  " .. tostring(value) .. RESET))
      return false
    end
  end
end
if boot_3f() then
  local env = _G
  env["___replLocals___"] = {}
  local scope = fennel.scope()
  for i, star in ipairs({"*1", "*2", "*3"}) do
    local mangled = ("_" .. i)
    scope.manglings[star] = mangled
    scope.unmanglings[mangled] = star
  end
  local function save_line(name)
    return string.format("local %s = ___replLocals___[%q]", (scope.manglings[name] or name), name)
  end
  local function bind_line(raw, mangled)
    return string.format("___replLocals___[%q] = %s", raw, mangled)
  end
  local function splice_save_locals(lua_source)
    local saves
    do
      local tbl_26_ = {}
      local i_27_ = 0
      for name in pairs(env.___replLocals___) do
        local val_28_ = save_line(name)
        if (nil ~= val_28_) then
          i_27_ = (i_27_ + 1)
          tbl_26_[i_27_] = val_28_
        else
        end
      end
      saves = tbl_26_
    end
    local binds
    do
      local tbl_26_ = {}
      local i_27_ = 0
      for raw, mangled in pairs(scope.manglings) do
        local val_28_
        if (scope.symmeta[raw] and not scope.gensyms[mangled]) then
          val_28_ = bind_line(raw, mangled)
        else
          val_28_ = nil
        end
        if (nil ~= val_28_) then
          i_27_ = (i_27_ + 1)
          tbl_26_[i_27_] = val_28_
        else
        end
      end
      binds = tbl_26_
    end
    local gap
    if string.find(lua_source, "\n") then
      gap = "\n"
    else
      gap = " "
    end
    local prefix
    if next(saves) then
      prefix = (table.concat(saves, " ") .. gap)
    else
      prefix = ""
    end
    local body, ret = string.match(lua_source, "^(.*)[\n ](return .*)$")
    if (body and next(binds)) then
      return (prefix .. body .. gap .. table.concat(binds, " ") .. gap .. ret)
    else
      return (prefix .. lua_source)
    end
  end
  local function allowed_globals()
    local tbl_26_ = {}
    local i_27_ = 0
    for k in pairs(env) do
      local val_28_
      if (type(k) == "string") then
        val_28_ = k
      else
        val_28_ = nil
      end
      if (nil ~= val_28_) then
        i_27_ = (i_27_ + 1)
        tbl_26_[i_27_] = val_28_
      else
      end
    end
    return tbl_26_
  end
  local function remember(value)
    local r = env.___replLocals___
    r["*3"] = r["*2"]
    r["*2"] = r["*1"]
    r["*1"] = value
    return nil
  end
  local function evaluate_source(source)
    local case_11_, case_12_ = pcall(fennel["compile-string"], source, {scope = scope, allowedGlobals = allowed_globals(), filename = "fnl", ["error-pinpoint"] = {PINPOINT, RESET}})
    if ((case_11_ == false) and (nil ~= case_12_)) then
      local msg = case_12_
      return {text = ("Compile error: " .. tostring(msg)), err = true}
    elseif ((case_11_ == true) and (nil ~= case_12_)) then
      local lua_source = case_12_
      local chunk = fennel["load-code"](splice_save_locals(lua_source), env, "@fnl")
      local n, vals = pack(pcall(chunk))
      if not vals[1] then
        return {text = ("Runtime error: " .. tostring(vals[2])), err = true}
      else
        remember(vals[2])
        local _13_
        do
          local tbl_26_ = {}
          local i_27_ = 0
          for i = 2, n do
            local val_28_ = fennel.view(vals[i])
            if (nil ~= val_28_) then
              i_27_ = (i_27_ + 1)
              tbl_26_[i_27_] = val_28_
            else
            end
          end
          _13_ = tbl_26_
        end
        return {text = table.concat(_13_, "  "), err = false}
      end
    else
      return nil
    end
  end
  local function blank_3f(text)
    return (not text or (nil ~= string.find(text, "^%s*$")))
  end
  local function print_result(result)
    if (result and result.text and (result.text ~= "")) then
      local color
      if result.err then
        color = FAIL
      else
        color = RESULT
      end
      for line in string.gmatch(result.text, "[^\n]+") do
        emit((color .. line .. RESET))
      end
      return nil
    else
      return nil
    end
  end
  local function evaluate(source)
    if blank_3f(source) then
      return emit((PROMPT .. "/fnl" .. RESET .. " <fennel code> -- e.g. " .. PROMPT .. "(.. \"Hi, \" (UnitName \"player\"))" .. RESET))
    else
      emit((PROMPT .. ">> " .. RESET .. source))
      return print_result(evaluate_source(source))
    end
  end
  SLASH_FENNEL1 = "/fnl"
  SLASH_FENNEL2 = "/fennel"
  SlashCmdList["FENNEL"] = evaluate
  return emit(string.format("|cff9fe88aFennelInWoW|r loaded -- Fennel %s. Type |cff7fbfff/fnl <code>|r.", (fennel.version or "?")))
else
  return nil
end