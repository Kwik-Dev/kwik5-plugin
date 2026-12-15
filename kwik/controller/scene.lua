local M = {}
local UI = require(kwikGlobal.ROOT.."controller.ApplicationUI")
-- Page lock / unlock (In-App Purchase). The guard reads `model.unlock` off the page module and
-- rewinds a page whose product is not in the store inventory; see components/kwik/page_unlock.lua.
local pageUnlock = require(kwikGlobal.ROOT.."components.kwik.page_unlock")

-- The props the last scene was built with. A reload does
-- `composer.removeScene(x); composer.gotoScene(x)`, which re-runs M.new and scene:create
-- with no params, while ApplicationContext:init (the only caller of setProps) does not
-- run again — so the rebuilt scene has no way to recover `props` on its own.
local sharedProps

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
        sharedProps = Props
        self.props = Props
        self.UI.props = Props
        self.UI.numberOfPages = #Props.scenes
        -- UI.currentBook       = Porps.appName
    end

    local guides = require(kwikGlobal.ROOT.."editor.parts.guides")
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
          -- A bare `composer.gotoScene(name)` carries no params: that is what
          -- custom/commands/page_reload.lua (page.reload) and languageAction do, and the
          -- rebuilt scene then had `UI.props == {}`, so every layer handler failed on a
          -- nil `props.appName`. Fall back to the props this scene was built with.
          local fallback = self.props or sharedProps or (self.app and self.app.props) or {}
          self.UI.props = fallback
          self.UI.numberOfPages = #(fallback.scenes or {})
          -- `scene.app` is assigned by ApplicationContext:init, which does not run for a
          -- rebuilt scene. Every component that reads `UI.scene.app` (thumbnailNavigation,
          -- page_navigation) needs it back.
          if self.app == nil then
            local ok, App = pcall(require, kwikGlobal.ROOT .. "controller.Application")
            if ok and App and App.get then
              self.app = App.get()
            end
          end
          print("Warning: scene:create - rebuilt without params, using this scene's props")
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
        guides:createGuides(self.view)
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
            -- After the page is on screen, not before: kwik4 let a locked page appear for a
            -- moment and then rewound it, which also makes an unlocked page look normal rather
            -- than blank. Runs on every show, and the guard is a no-op without model.unlock.
            pageUnlock.guard(self)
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
      guides:removeGuides()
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
