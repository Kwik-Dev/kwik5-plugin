-------------------------------------------------------------------------------
-- Base Scene Common Module
-- Shared scene functionality for behavior-tree scene wrappers
-------------------------------------------------------------------------------

local composer = require("composer")

local M = {}

local function mergeOptions(defaults, overrides)
    local merged = {}
    for k, v in pairs(defaults or {}) do
        merged[k] = v
    end
    for k, v in pairs(overrides or {}) do
        merged[k] = v
    end
    return merged
end

function M.new(options)
    local config = mergeOptions({
        returningSceneName = nil,
        resetUiOnShow = false,
        resetPlayerChoice = false,
        resetTreeStarted = false,
        callResetActionModules = false,
        enableAutoTick = false,
        autoTickDelay = 100,
        autoTickTag = "behaviorTreeTick",
        cancelBlinkTag = false,
        verboseButtonLogs = false,
    }, options)

    local BaseScene = {}
    BaseScene.__index = BaseScene

    function BaseScene:new(sceneType)
        local scene = composer.newScene()
        local composerMeta = getmetatable(scene)

        local newMeta = {
            __index = function(t, k)
                local baseMethod = BaseScene[k]
                if baseMethod ~= nil then
                    return baseMethod
                end
                if composerMeta and composerMeta.__index then
                    if type(composerMeta.__index) == "function" then
                        return composerMeta.__index(t, k)
                    else
                        return composerMeta.__index[k]
                    end
                end
                return nil
            end
        }

        setmetatable(scene, newMeta)
        scene.sceneType = sceneType or "base"
        return scene
    end

    function BaseScene:initializeDisplay(sceneGroup, layoutConfig)
        local displayManager = require("Behavior.display_manager")

        self.objs = self.objs or {}

        local layers = displayManager.createSceneLayers(sceneGroup)
        self.objs.background = layers.background
        self.objs.characterGroup = layers.characters
        self.objs.uiGroup = layers.ui

        local backgroundElements = displayManager.createBackgroundLayer(self.objs.background, {
            image = layoutConfig.background,
        })
        self.objs.vignette = backgroundElements.vignette
    end

    function BaseScene:initializeDialogueInterface(onNextCallback, layoutParams)
        if not self.objs or not self.objs.uiGroup then
            print("Warning: UI group not initialized. Call initializeDisplay first.")
            return
        end

        local displayManager = require("Behavior.display_manager")
        local params = layoutParams or {}

        params.onRelease = function()
            if config.verboseButtonLogs then
                print("========== BUTTON ONRELEASE FIRED ==========")
            end

            if config.cancelBlinkTag then
                transition.cancel("buttonBlink")
            end

            if self.objs.nextButton then
                transition.cancel(self.objs.nextButton)
                self.objs.nextButton.alpha = 1.0
                self.objs.nextButton.isVisible = false
            end

            -- Prevent the same tap-up gesture from propagating to underlying
            -- choice buttons when UI layers overlap momentarily.
            if self.objs then
                self.objs._suppressChoiceTapUntil = (system.getTimer() or 0) + 250
            end

            if onNextCallback then
                onNextCallback()
            end

            if config.verboseButtonLogs then
                print("========== BUTTON ONRELEASE COMPLETE ==========")
            end
        end

        local uiElements = displayManager.createDialogueInterface(self.objs.uiGroup, params)

        self.objs.dialogueText = uiElements.dialogueText
        self.objs.nextButton = uiElements.nextButton

        self.objs.nextButton.isVisible = true
        self.objs.nextButton.alpha = 1.0
    end

    function BaseScene:changeBackground(imagePath)
        if not self.objs.background then
            print("Warning: Background group not found")
            return false
        end

        local displayManager = require("Behavior.display_manager")

        for i = self.objs.background.numChildren, 1, -1 do
            local child = self.objs.background[i]
            if child then
                child:removeSelf()
            end
        end

        local backgroundElements = displayManager.createBackgroundLayer(self.objs.background, {
            image = imagePath,
        })
        self.objs.vignette = backgroundElements.vignette

        print("Changed background to: " .. imagePath)
        return true
    end

    function BaseScene:onShow(phase)
        if phase == "will" then
            print(self.sceneType .. " scene showing")

            if config.returningSceneName then
                local previousScene = composer.getSceneName("previous")
                self._returningFromScene = (previousScene == config.returningSceneName)
            else
                self._returningFromScene = false
            end

            if config.resetUiOnShow then
                if self.view then
                    self.view.isVisible = true
                    self.view.alpha = 1
                end

                if self.objs then
                    if self.objs.dialogBox then
                        self.objs.dialogBox.isVisible = true
                        self.objs.dialogBox.alpha = 1
                    end
                    if self.objs.dialogueText then
                        self.objs.dialogueText.isVisible = true
                        self.objs.dialogueText.alpha = 1
                    end
                    if self.objs.nextButton then
                        self.objs.nextButton.isVisible = false
                        self.objs.nextButton.alpha = 1
                    end
                end
            end

            if config.resetPlayerChoice and self.objs then
                self.objs.playerChoice = nil
            end

            if config.resetTreeStarted then
                self._treeStarted = false
            end

            if config.callResetActionModules and self.resetActionModules then
                self:resetActionModules()
            end

            if self.behaviorTree then
                local common = require("behaivor.common_helpers")
                self.treeController = common.createManualBehaviorTree(self.behaviorTree, self.conditionController)

                if self.objs then
                    self.objs.treeController = self.treeController
                end

                local ChoiceDisplay = self.ChoiceDisplay
                if ChoiceDisplay then
                    ChoiceDisplay.treeController = self.treeController
                end

                print("Use the Next button to advance through the story")
            end
        elseif phase == "did" then
            print(self.sceneType .. " scene visible")

            if config.enableAutoTick then
                timer.cancel(config.autoTickTag)

                if self.treeController and not self.treeController.isComplete and not self._treeStarted then
                    self._treeStarted = true
                    timer.performWithDelay(config.autoTickDelay, function()
                        if self.treeController and not self.treeController.isComplete then
                            self.treeController:tick()
                        end
                    end, 1, config.autoTickTag)
                end

                if self._returningFromScene then
                    self._returningFromScene = false
                end
            end
        end
    end

    function BaseScene:onHide(phase)
        if phase == "will" then
            print(self.sceneType .. " scene hiding")

            if self.treeController then
                self.treeController = nil
            end

            audio.stop()
        end
    end

    function BaseScene:onDestroy()
        print(self.sceneType .. " scene destroyed")

        if self.ChoiceDisplay then
            self.ChoiceDisplay:cleanup()
        end

        if self.treeController then
            self.treeController = nil
        end
        if self.behaviorTree then
            self.behaviorTree = nil
        end

        self.objs = nil
    end

    function BaseScene:setupEventListeners()
        self:addEventListener("show", function(event)
            self:onShow(event.phase)
        end)

        self:addEventListener("hide", function(event)
            self:onHide(event.phase)
        end)

        self:addEventListener("destroy", function(event)
            self:onDestroy()
        end)
    end

    return BaseScene
end

return M
