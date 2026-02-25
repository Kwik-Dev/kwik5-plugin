local M = {}
local UI = require(kwikGlobal.ROOT.."controller.ApplicationUI")

local composer = require("composer")
composer.recycleOnSceneChange = false
-- TBI should be the recycleOnSceneChange?
-- [[
  -- https://forums.solar2d.com/t/runtime-error-bad-argument-2/311235/10
  --  self.view:insert(self.UI.sceneGroup)
--]]

M.new = function(sceneName, model)
    -- sceneName is like App.book01.scenes.page01.index
    local parent = sceneName:match("(.-)[^%.]+$")
    local scene = composer.newScene(sceneName)
    scene._composerFileName = nil
    local componentFolder = sceneName:gsub(".index", "")
    scene.classType = sceneName
    local page = componentFolder:sub(componentFolder:match('^.*()%.')+1)
    -- print("@@@@", page)
    model.page = page
    scene.UI = UI.create(scene, model)
    scene.model = model
    scene.customCommands = nil
    --
    function scene:setProps (Props)
        self.UI.props = Props
        self.UI.numberOfPages = #Props.scenes
        -- UI.currentBook       = Porps.appName
    end

    local function addCenterDebugOverlay(targetScene)
      if targetScene._centerOverlay then
        return
      end

      local screenCrossH = display.newLine(display.contentCenterX - 20, display.contentCenterY, display.contentCenterX + 20, display.contentCenterY)
      local screenCrossV = display.newLine(display.contentCenterX, display.contentCenterY - 20, display.contentCenterX, display.contentCenterY + 20)
      screenCrossH:setStrokeColor(0.2, 1, 0.2, 0.9)
      screenCrossV:setStrokeColor(0.2, 1, 0.2, 0.9)
      screenCrossH.strokeWidth = 2
      screenCrossV.strokeWidth = 2
      targetScene.view:insert(screenCrossH)
      targetScene.view:insert(screenCrossV)

      targetScene._centerOverlay = {
        screenCrossH,
        screenCrossV
      }
    end

    local function removeCenterDebugOverlay(targetScene)
      if targetScene._centerOverlay == nil then
        return
      end
      for i = 1, #targetScene._centerOverlay do
        display.remove(targetScene._centerOverlay[i])
      end
      targetScene._centerOverlay = nil
    end
    ------------------------------------------------------------
    ------------------------------------------------------------
    function scene:create(event)
      if self.UI.props.appName == nil then
        -- Check if params exist before accessing
        if event.params and event.params.sceneProps then
          self.calssType = event.params.sceneProps.classType
          self.UI = event.params.sceneProps.UI
          self.model = event.params.sceneProps.model
          self.getCommands = event.params.sceneProps.getCommands
          self.app = event.params.sceneProps.app
        else
          print("Warning: scene:create - event.params or event.params.sceneProps is nil")
        end
      end
      --
      -- local sceneGroup = self.view -- this comes from composer
      --self.UI.sceneGroup = self.view
      --
      if self.UI.props.editor  then
        -- self.UI.sceneGroup.x = display.contentCenterX
        -- self.UI.sceneGroup.y = display.contentCenterY
        -- self.UI.sceneGroup.anchorX = .5
        -- self.UI.sceneGroup.anchorY = .5
      end

      self.view:insert(self.UI.sceneGroup)

      self.UI:create(event.params)
      if self.UI.props and self.UI.props.editor then
        addCenterDebugOverlay(self)
      end
      if self.model.onInit then self.model.onInit(self.UI) end
      self.app:dispatchEvent({name = "onRobotlegsViewCreated", target = self, UI=self.UI})

    end
    --
    function scene:show(event)
        self.isActive = true
        local sceneGroup = self.view
        if event.phase == "will" then
            self.UI:willShow(event.params)
        elseif event.phase == "did" then
            self.UI:didShow(event.params)
            self.app:dispatchEvent({name = "onRobotlegsViewDidShow", target = self, UI=self.UI})
        end
    end
    --
    function scene:hide(event)
        if event.phase == "will" then
          self.isActive = false
            if event.parent then event.parent.UI:resume() end
            self.UI:didHide(event.params)
        elseif event.phase == "did" then
          self.app:dispatchEvent({name = "onRobotlegsViewDidHide", target = self, UI=self.UI})
        end
    end
    --
    function scene:destroy(event)
      removeCenterDebugOverlay(self)
        self.UI:destroy(event.params)
        self.app:dispatchEvent({name = "onRobotlegsViewDestroyed", target = self,UI=self.UI})
    end

    function scene:init(event)
      print("scene:init") -- never called?
      self.UI:init()
      -- self.view = display.newGroup()
      -- self.view.x = display.contentCenterX
      -- self.view.y = display.contentCenterY
      -- self.UI.sceneGroup.x = display.contentCenterX
      -- self.UI.sceneGroup.y = display.contentCenterY
      -- self.UI.sceneGroup.anchorX = .5
      -- self.UI.sceneGroup.anchorY = .5
      -- self.view:insert(self.sceneGroup)
    end

    function scene:transition(event)
        transition.to(self.view, event.params)
    end
    --
    scene:addEventListener("init", scene)
    scene:addEventListener("transition", scene)

    scene:addEventListener("create", scene)
    scene:addEventListener("show", scene)
    scene:addEventListener("hide", scene)
    scene:addEventListener("destroy", scene)
    --
    function scene:getCommands()
        local commands = self.customCommands or {}
        -- print("$$$$$$", #commands)
        -- local commands = {"initMenu","printStack",
        --    "layersList.select", "layersList.drag",
        --    "layerProps.new", "layerProps.update","layerProps.attachFile", "layerProps.drag"
        -- }
        local function iterator(layers)
            if type(layers) == "table" then
                for i = 1, #layers do
                    local layer = layers[i]
                    for name, value in pairs(layer) do
                        --print(name, #value)
                        -- print("", "string")
                        if value.commands then
                            for k, eventName in pairs(value.commands) do
                               -- print("", name .. "." .. eventName)
                                table.insert(commands,
                                             name .. "." .. eventName)
                            end
                        elseif value.types then
                            -- do nothing
                        else
                            if #value == 0 then
                                -- do nothing
                            else
                                iterator(value)
                            end
                            -- print("", value, parent)
                        end
                    end
                end
            end
        end
        -- for layers
        -- iterator(self.model.components.layers)
        for i=1, #self.model.commands do
            table.insert(commands, self.model.commands[i])
        end
        return commands
    end

    --
    -- orientation
    --
    local function applySceneGroupTransform(sceneGroup)
      local scale = kwikGlobal.scale or 0.25
      sceneGroup.xScale = scale
      sceneGroup.yScale = scale
      sceneGroup.x = display.contentCenterX * (1 - scale)
      sceneGroup.y = display.contentCenterY * (1 - scale)
    end

    local function onOrientationChange(event)
      if scene.view and scene.UI and scene.UI.sceneGroup then
        applySceneGroupTransform(scene.UI.sceneGroup)
        print("[center:orientation]", event.type, event.delta,
          "cw/ch", display.contentWidth, display.contentHeight,
          "group x/y", scene.UI.sceneGroup.x, scene.UI.sceneGroup.y,
          "group s", scene.UI.sceneGroup.xScale, scene.UI.sceneGroup.yScale)
      end
    end
    Runtime:addEventListener ("orientation", onOrientationChange)

    return scene

end

return M
