-- Page lock / unlock — the runtime half of kwik4's "In-App Unlock" page property.
--
-- A page module declares what sells it, in `App/<book>/<page>.lua`:
--
--   local model = {
--     components = { ... },
--     commands   = { ... },
--     -- product: a name from components/store/model.lua's catalogue
--     -- redirect: the page to rewind to when the product is not owned
--     -- delay:    seconds the locked page stays on screen first (default 0.5)
--     -- hideGroup: true hides the locked page outright instead of rewinding
--     unlock = { product = "page03", redirect = "page01", delay = 0.5 },
--     onInit = function(scene) end
--   }
--
-- `resources/template/pageX.lua` renders that block from the page model, so the editor and a
-- hand-authored page module produce the same field.
--
-- The store is the project's own glue (`components/store/IAP.lua`), exactly as kwik4 shipped
-- it: the plugin owns the guard, the project owns the catalogue and the store IDs. A project
-- that declares `unlock` without the store keeps its page visible and prints one diagnosis —
-- trapping a reader behind a page they cannot buy would be worse than an unprotected page.

local M = {}

local DEFAULT_DELAY = 0.5

local function inventory()
  local ok, mod = pcall(require, "components.store.IAP")
  if not ok or type(mod) ~= "table" then
    return nil
  end
  return mod
end

-- isUnlocked(IAP, product) -> boolean. Both inventory spellings are accepted: the catalogue
-- name itself, and kwik4's `unlock_<product>` alias.
local function isUnlocked(IAP, product)
  if type(IAP.isUnlocked) == "function" then
    return IAP.isUnlocked(IAP, product) and true or false
  end
  if type(IAP.getInventoryValue) ~= "function" then
    return false
  end
  return (IAP.getInventoryValue(IAP, product) or IAP.getInventoryValue(IAP, "unlock_" .. product))
    and true or false
end

-- M.guard(scene) — called from scene:show "did", after the page is on screen.
function M.guard(scene)
  local unlock = scene and scene.model and scene.model.unlock
  if type(unlock) ~= "table" then
    return false
  end
  local product = unlock.product
  if product == nil or product == "" then
    return false
  end
  local UI = scene.UI
  local IAP = inventory()
  if IAP == nil then
    print("[kwik] page lock: page " .. tostring(scene.model.page) .. " declares unlock.product="
      .. tostring(product) .. " but components/store/IAP.lua is missing; the page stays visible")
    return false
  end
  if isUnlocked(IAP, product) then
    return false
  end

  local redirect = unlock.redirect
  if unlock.hideGroup or redirect == nil or redirect == "" then
    -- Fully hidden: kwik4's locked-page-with-no-redirect case.
    if UI and UI.sceneGroup then
      UI.sceneGroup.alpha = 0
      UI.sceneGroup.isVisible = false
    end
    return true
  end

  local delay = tonumber(unlock.delay)
  if delay == nil then
    delay = DEFAULT_DELAY
  end
  local app = require(kwikGlobal.ROOT .. "controller.Application").get()
  if app == nil then
    print("[kwik] page lock: no Application, cannot rewind to " .. tostring(redirect))
    return false
  end
  -- One shot: the rewind must not repeat. The id is recorded in UI.timers so the editor's
  -- page teardown (Application:showView cancels every UI.timers entry) can drop it; on a device
  -- the delay is short enough that leaving the page first is not a case worth more machinery.
  local timerId
  timerId = timer.performWithDelay(math.max(delay, 0) * 1000, function()
    if UI then UI.timers["pageUnlockTimer"] = nil end
    app:showView(redirect)
  end, 1)
  if UI then UI.timers["pageUnlockTimer"] = timerId end
  return true
end

return M
