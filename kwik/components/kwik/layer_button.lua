local M = {}
--
local widget = require("widget")
local app = require "Application"

-- The store is project glue (`components/store/*.lua`, the files kwik4's tutorial told you to
-- edit), not plugin code. Resolve it on use: a project that hides a Buy button but never ships
-- the store got "module 'components.store.IAP' not found" out of layer creation.
local function store()
  local ok, mod = pcall(require, "components.store.IAP")
  if not ok or type(mod) ~= "table" then
    print("[kwik] button: buyProductHide is set but components/store/IAP.lua is missing; "
      .. "the button will not be hidden after purchase")
    return nil
  end
  return mod
end

-- unlocked(IAP, product) -> boolean. The inventory key has been spelled both ways in kwik4
-- projects (`<product>` from the catalogue, `unlock_<product>` from the page guard); accept
-- either so a project does not have to rename its catalogue to hide the button.
local function unlocked(IAP, product)
  if product == nil or product == "" then
    return false
  end
  if type(IAP.isUnlocked) == "function" then
    return IAP.isUnlocked(IAP, product) and true or false
  end
  if type(IAP.getInventoryValue) ~= "function" then
    return false
  end
  return (IAP.getInventoryValue(IAP, "unlock_" .. product) or IAP.getInventoryValue(IAP, product))
    and true or false
end


--
function M:createButton(UI)
  local sceneGroup = UI.sceneGroup
  local layerName = self.properties.target
  local obj = sceneGroup[layerName]
  local props = self.properties
  -- print(self.properties.target, props.eventType)
  if props.type ~= "group" and props.eventType == "touch"   then
      local function onReleaseHandler(event)
         print("onReleaseHandler")
          if event.target.enabled == nil or event.target.enabled then
              event.target.type = "touch"
              if self.TV then
                  if event.target.isKey then
                      UI.scene:dispatchEven{name = self.actions.onTap, event = event}
                  end
              else
                  -- print("###", self.actions.onTap)
                  UI.scene:dispatchEvent{name = self.actions.onTap, event = event}
              end
          end
      end

      -- local path1 = system.pathForFile( UI.props.imgDir ..self.layerProps.imagePath, system.ResourceDirectory)
      -- local path2 = system.pathForFile( UI.props.imgDir ..UI.page.."/"..props.over..".png", system.ResourceDirectory)

      local path1 =  UI.props.imgDir ..UI.page.."/"..self.layerProps.name.."."..self.layerProps.type
      local path2
      if type(props.over) == "string" and props.over ~="NIL" and props.over:len() > 0 then
        path2 = UI.props.imgDir ..UI.page.."/"..props.over..".png"
      end

      -- print(path1)
      -- print(path2)

      if path1 then
        -- print("------- widget.newButton")
        local posX, posY = obj.x, obj.y
        local alpha = obj.alpha
        obj.alpha = 0 -- remove?

        obj =
            widget.newButton {
            id          = self.name,
            defaultFile = path1,
            overFile    = path2,
            width       = self.layerProps.width/4,
            height      = self.layerProps.height/4,
            onRelease   = onReleaseHandler,
            baseDir     =  system.ResourceDirectory, -- UI.props.systemDir
        }
        --
        if obj == nil then
          print ("@@@@ Error create widget @@@@", path1, path2)
        end
        obj.x, obj.y  = posX, posY
        obj.alpha = alpha
        sceneGroup:insert(obj)
        sceneGroup[self.name] = obj
        obj.on = onReleaseHandler
      else
          print ("@@@@ Error@@@@", path1, path2)
      end
  end
    --
    -- kwik5/templates/Solar2D/scenes/pageXXX/images/image_renderer.lua
    --   for instance  obj.enterFrame = infinityBack
    --
    --   setImage(obj, model) then
    --

  if props.mask and props.mask:len() > 0 and props.mask~="NIL" then
      local path = system.pathForFile(  UI.props.imgDir ..UI.page.. "/"..props.mask..".png", system.ResourceDirectory)
      if path then
        -- print( UI.props.imgDir ..UI.page.. "/"..props.mask)
        local mask = graphics.newMask( UI.props.imgDir ..UI.page.."/".. props.mask..".png", UI.props.systemDir)
        obj:setMask(mask)
      end
  end

  local sceneGroup = UI.sceneGroup
  local layers = UI.layers

  -- The interaction panel lists `properties`, so the generated module carries the two In-App
  -- Purchase fields there; older modules carry them at module level. Accept both.
  local buyHide = props.buyProductHide
  if buyHide == nil then buyHide = self.buyProductHide end
  if buyHide then
    local IAP = store()
    if IAP and type(IAP.init) == "function" then
      -- init() reads components/store/model.lua itself (catalogue, alerts, debug). The old
      -- call passed five positional arguments into a six-parameter signature, so `name` was
      -- the catalogue and `catalogue` was the restore-alert function.
      IAP:init()
    end
  end

  return obj
end

function M:init()
end
--
--

function M:addEventListener(UI)
    local sceneGroup = UI.sceneGroup
    local layers = UI.layers
    local props = self.properties
    local actions = self.actions
    local layerName = props.target

    -- Tap
    if props.eventType  == "tap" and props.btaps and sceneGroup[layerName] then
      -- print("addEventListener forbtaps", layerName, props.btaps)
        --
        local obj = sceneGroup[layerName]
        local eventName = actions.onTap
        -- print(layerName, obj)
        if obj.tap == nil then
          function obj:tap(event)
            -- print("tap")
            event.UI = UI
            if props.enabled or props.enabled == nil then
              if props.btaps and event.numTaps then
                if event.numTaps == props.btaps then
                  -- print("tap", eventName)
                    UI.scene:dispatchEvent({name=eventName, event = event})
                end
              else
                -- print("###", eventName)
                    UI.scene:dispatchEvent({name=eventName, event = event})
              end
            end
          end
        end
        -- print("@@@addEventListener")
        obj:addEventListener("tap",obj)
    end
    --
    -- The two In-App Purchase properties live on the generated button *module*
    -- (`buyProductHide = true, product = "page03"`) because that is where the template emits
    -- them; `createButton` above already reads them off `self`. This block used to read them off
    -- `self.properties`, where they never are, so the button that had just been bought stayed on
    -- screen. Accept either spelling.
    local buyProductHide = self.buyProductHide
    if buyProductHide == nil then buyProductHide = props.buyProductHide end
    local product = self.product
    if product == nil then product = props.product end
    if buyProductHide then
      local IAP = store()
      --Hide button if purchase was already made
      if IAP and unlocked(IAP, product) then
          --This page was purchased, do not show the BUY button
          if sceneGroup[layerName] then
            sceneGroup[layerName].alpha = 0
          end
      end
    end
end
--
function M:removeEventListener(UI)
    local layers = UI.layers
    local sceneGroup = UI.sceneGroup
    local props = self.properties
    local layerName = props.target
    -- Tap
    if props.btaps and sceneGroup[layerName] then
      local obj = sceneGroup[layerName]
      obj:removeEventListener("tap", obj)
    end
end
--
function M:destroy(UI)
end

M.set = function(model)
  return setmetatable( model, {__index=M})
end

--
return M
