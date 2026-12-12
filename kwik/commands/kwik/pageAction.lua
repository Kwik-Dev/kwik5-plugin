local M = {}
local Application = require(kwikGlobal.ROOT.."controller.Application")
local composer = require("composer")

-- The navigation panel lives in the *project* (`custom/components/page_navigation.lua`),
-- not in the plugin, and a project that never shows a navigation bar may not ship it at
-- all. Resolving it at module load turned every page boot into
-- "module 'custom.components.page_navigation' not found", so it is resolved on use and a
-- miss is a printed diagnosis rather than a crash.
local function navigation()
  local ok, mod = pcall(require, "custom.components.page_navigation")
  if not ok or type(mod) ~= "table" then
    return nil
  end
  return mod
end

local function navigationVisible(nav)
  if type(nav.isVisible) == "boolean" then
    return nav.isVisible
  end
  if nav.instance then
    return nav.instance.isVisible ~= false
  end
  return false
end

-- Normalise the `mode` argument: the template passes a string, the editor's props panel
-- may pass a boolean, and an old rendered module passes nothing at all.
local function showModeOf(mode)
  if mode == true then return "show" end
  if mode == false then return "hide" end
  local text = tostring(mode or ""):lower()
  if text == "show" or text == "on" or text == "true" then return "show" end
  if text == "hide" or text == "off" or text == "false" then return "hide" end
  return "toggle"
end

--
function M:autoPlay(effect, delay, duration)
  local options = {}
  local app = Application.get()
  delay = delay or 0
  if effect and effect ~= "" then
    options = { effect = effect, time = duration }
  end
  app:autoPlay(delay, options)
end

function M:autoPlayCancel()
  local app = Application.get()
  -- `autoPlayCacnel` was a misspelling of a method that has never existed.
  if app.autoPlayTimer then
    app:autoPlayCancel()
  end
end

--
-- page.showHideNavigation — show, hide, or toggle the navigation bar.
--
-- `mode` is the action's one parameter: "show", "hide", or "" (toggle). It is what the
-- catalogue at resources/template/commands/model.lua declares, and what
-- pageX/actionX.lua renders as AC.Page:showHideNavigation("{{mode}}").
--
-- Returns the resulting visibility so an in-page check (Solar2D/selfcheck/navigation.lua)
-- can assert the call did what it claims instead of only that it did not raise.
function M:showHideNavigation(mode)
  local nav = navigation()
  if not nav then
    print("[kwik] page.showHideNavigation: custom/components/page_navigation.lua is missing")
    return false
  end
  if type(nav.show) ~= "function" or type(nav.hide) ~= "function" then
    print("[kwik] page.showHideNavigation: the navigation component has no module-level show/hide")
    return navigationVisible(nav)
  end
  --
  local requested = showModeOf(mode)
  local visible = navigationVisible(nav)
  if requested == "show" then
    nav.show()
    visible = true
  elseif requested == "hide" then
    nav.hide()
    visible = false
  elseif visible then
    nav.hide()
    visible = false
  else
    nav.show()
    visible = true
  end
  -- One source of truth: the module flag and the live instance agree, so a page change
  -- that hides the panel (thumbnailNavigation:didShow) cannot leave the toggle inverted.
  nav.isVisible = visible
  if nav.instance then
    nav.instance.isVisible = visible
  end
  return visible
end--
--
function M:reloadPage(canvas)
  local app = Application.get()
  if canvas and app then
    app.reloadCanvas = 0
  end
  composer.gotoScene("custom.commands.page_reload")
end
--
function M:gotoPage(pageName, effect, delay, duration)
  local app = Application.get()
  local options = {}
  local scene = app.scene.UI.page
  if pageName == "PREVIOUS" then
    for i, v in next, app.props.scenes do
      if v == scene then
         if i == 1 then
          scene = app.props.scenes[#app.props.scenes]
         else
          scene = app.props.scenes[i-1]
         end
         break
      end
    end
  elseif pageName == "NEXT" then
    for i, v in next, app.props.scenes do
      if v == scene then
         if i == #app.props.scenes then
          scene = app.props.scenes[1]
         else
          scene = app.props.scenes[i+1]
         end
         break
      end
    end
  else
    scene = pageName
  end
  ---
  local myClosure_switch= function()
      -- if nil~= composer.getScene("views.page0"..pnum.."Scene") then
      --    composer.removeScene("views.page0"..pnum.."Scene", true)
      -- end
      if effect and effect ~="" then
         options =  { effect = effect,  time= duration*1000}
      end
      -- print(debug.traceback())
      app:showView(scene, options)
  end
  if delay and delay > 0 then
    -- print("#### gotoPage performWithDelay")
    local t = timer.performWithDelay(delay, myClosure_switch, 1)
    app.scene.UI.timers["pageActionTimer"] = t
  else
    -- print("#### gotoPage ")
    myClosure_switch()
  end
end
--
return M
