local M = {}

-- `purchase` is the action class behind Buy Product / Restore Product
-- (resources/template/commands/pageX/actionX.lua renders `AC.Purchase:buy("{{product}}")`
-- and `AC.Purchase:restore()`).
--
-- The store itself is *project* glue, not plugin code: kwik4 shipped it as
-- `components/store/{model,IAP,view}.lua` and told the reader to edit it per project (product
-- IDs, salt). kwik5 keeps that layout — `require("components.store.IAP")` resolves through the
-- project's resource directory — so this module resolves it at call time and reports a missing
-- module instead of failing at page boot, which is what used to happen when the class was
-- selected in a stock project.

local MISSING = "[kwik] purchase: components/store/IAP.lua is missing from this project. "
  .. "Copy components/store/{model,IAP,view}.lua from kwik5-project-template "

-- iap() -> the project's store glue, or nil with one printed diagnosis.
local function iap()
  local ok, mod = pcall(require, "components.store.IAP")
  if not ok or type(mod) ~= "table" then
    print(MISSING)
    return nil
  end
  return mod
end

-- The store layer spells its entry points differently depending on who wrote it
-- (`restore` / `restorePurchases`, `buy` / `buyBook`). Take the one that exists rather than
-- requiring a specific spelling.
local function call(IAP, names, ...)
  for i = 1, #names do
    local fn = IAP[names[i]]
    if type(fn) == "function" then
      return fn(IAP, ...)
    end
  end
  print("[kwik] purchase: components/store/IAP.lua has no " .. table.concat(names, " or "))
  return nil
end

local function unavailable()
  native.showAlert("Alert", "Store purchases are not available, please try again later", { "OK" })
end

-- canMake(IAP) -> boolean. A missing `canMakePurchases` is not a "no": the module may have
-- written the store layer without it, and refusing the purchase would be a guess.
local function canMake(IAP)
  local fn = IAP.canMakePurchases
  if type(fn) ~= "function" then
    return true
  end
  return fn(IAP) and true or false
end

-- M:buy(product) — start the purchase for one product name from the catalogue
-- (components/store/model.lua). On the Simulator iap_badger always runs in debug mode, so this
-- completes without a real store.
function M:buy(product)
  local IAP = iap()
  if IAP == nil then
    return false
  end
  if not canMake(IAP) then
    unavailable()
    return false
  end
  call(IAP, { "buy", "buyProduct", "buyBook" }, product)
  return true
end

-- M:restore() — ask the store to restore earlier purchases. The catalogue declares
-- `_target`, but nothing reaches this call: restore is account-wide.
function M:restore()
  local IAP = iap()
  if IAP == nil then
    return false
  end
  if not canMake(IAP) then
    unavailable()
    return false
  end
  call(IAP, { "restorePurchases", "restore" })
  return true
end
--
function M:refund()
  --Add code for refund
end
--
return M
