-------------------------------------------------------------------------------
-- Choice Base Common Module
-- Shared base for creating and managing player choice buttons
-------------------------------------------------------------------------------

local ChoiceBase = {}
ChoiceBase.__index = ChoiceBase

ChoiceBase.defaultStyle = {
    width = 25,
    height = 8,
    cornerRadius = 4,
    fillColor = {0.2, 0.3, 0.5},
    strokeColor = {0.8, 0.8, 0.8},
    strokeWidth = 2,
    font = native.systemFontBold,
    fontSize = 10,
    textColor = {1, 1, 1},
    paddingHorizontal = 12,
    paddingVertical = 6,
}

function ChoiceBase:new(config)
    local instance = {}
    setmetatable(instance, {__index = self})
    if config and config.defaultStyle then
        instance.defaultStyle = config.defaultStyle
    end
    return instance
end

function ChoiceBase:createChoiceButton(parentGroup, label, x, y, choiceValue, onChoiceSelected, style)
    style = style or {}
    local baseStyle = self.defaultStyle or ChoiceBase.defaultStyle

    local buttonStyle = {
        width = style.width or baseStyle.width,
        height = style.height or baseStyle.height,
        cornerRadius = style.cornerRadius or baseStyle.cornerRadius,
        fillColor = style.fillColor or baseStyle.fillColor,
        strokeColor = style.strokeColor or baseStyle.strokeColor,
        strokeWidth = style.strokeWidth or baseStyle.strokeWidth,
        font = style.font or baseStyle.font,
        fontSize = style.fontSize or baseStyle.fontSize,
        textColor = style.textColor or baseStyle.textColor,
        paddingHorizontal = style.paddingHorizontal or baseStyle.paddingHorizontal or 0,
        paddingVertical = style.paddingVertical or baseStyle.paddingVertical or 0,
    }

    local button = display.newRoundedRect(
        parentGroup,
        x,
        y,
        buttonStyle.width + buttonStyle.paddingHorizontal * 2,
        buttonStyle.height + buttonStyle.paddingVertical * 2,
        buttonStyle.cornerRadius
    )
    button.strokeWidth = buttonStyle.strokeWidth
    button:setFillColor(unpack(buttonStyle.fillColor))
    button:setStrokeColor(unpack(buttonStyle.strokeColor))

    local buttonText = display.newText({
        parent = parentGroup,
        text = label,
        x = x,
        y = y,
        font = buttonStyle.font,
        fontSize = buttonStyle.fontSize,
    })
    buttonText:setFillColor(unpack(buttonStyle.textColor))

    button.isVisible = false
    buttonText.isVisible = false

    button.label = buttonText
    button.choiceValue = choiceValue

    button:addEventListener("touch", function(event)
        local phase = event.phase

        if phase == "began" then
            display.getCurrentStage():setFocus(button)
            button.isFocus = true
            return true
        end

        if not button.isFocus then
            return false
        end

        if phase == "ended" or phase == "cancelled" then
            display.getCurrentStage():setFocus(nil)
            button.isFocus = false

            if phase == "cancelled" then
                return true
            end

            local now = system.getTimer() or 0
            local suppressUntil = self.sceneObjs and self.sceneObjs._suppressChoiceTapUntil or 0
            if suppressUntil and now < suppressUntil then
                print("Choice tap suppressed (now=" .. tostring(now) .. ", suppressUntil=" .. tostring(suppressUntil) .. ")")
                return true
            end

            if onChoiceSelected then
                onChoiceSelected(choiceValue, button)
            end
            return true
        end

        return true
    end)

    return button
end

function ChoiceBase:createChoiceButtons(parentGroup, choices, onChoiceSelected, style)
    local buttons = {}

    for _, choice in ipairs(choices) do
        local button = self:createChoiceButton(
            parentGroup,
            choice.label,
            choice.x,
            choice.y,
            choice.value,
            onChoiceSelected,
            style
        )
        buttons[choice.value] = button
    end

    return buttons
end

function ChoiceBase:showButtons(buttons)
    for _, button in pairs(buttons) do
        if button and button.label then
            button.isVisible = true
            button.label.isVisible = true
        end
    end
end

function ChoiceBase:hideButtons(buttons)
    for _, button in pairs(buttons) do
        if button and button.label then
            button.isVisible = false
            button.label.isVisible = false
        end
    end
end

function ChoiceBase:removeButtons(buttons)
    for _, button in pairs(buttons) do
        if button then
            if button.label then
                button.label:removeSelf()
            end
            button:removeSelf()
        end
    end
end

function ChoiceBase:bringToFront(parentGroup)
    if parentGroup then
        parentGroup:toFront()
    end
end

function ChoiceBase:initialize(sceneGroup, sceneObjs, treeController, choices)
    self.choiceGroup = display.newGroup()
    sceneGroup:insert(self.choiceGroup)

    self.sceneObjs = sceneObjs
    self.treeController = treeController

    self.buttons = self:createChoiceButtons(
        self.choiceGroup,
        choices,
        function(choice, button) self:onChoiceSelected(choice, button) end,
        nil
    )

    return self.choiceGroup
end

function ChoiceBase:_onChoiceSelected(choice, button, callback)
    local now = system.getTimer() or 0
    local suppressUntil = self.sceneObjs and self.sceneObjs._suppressChoiceTapUntil or 0
    if suppressUntil and now < suppressUntil then
        print("Choice selection ignored during suppression window (choice=" .. tostring(choice) .. ", now=" .. tostring(now) .. ", suppressUntil=" .. tostring(suppressUntil) .. ")")
        return
    end

    print("Player chose: " .. choice)

    if self.sceneObjs then
        self.sceneObjs.playerChoice = choice
    end

    self:hideChoiceButtons()

    callback()

    if self.treeController and not self.treeController.isComplete then
        self.treeController:tick()
    end
end

function ChoiceBase:showChoiceButtons()
    if self.sceneObjs then
        self.sceneObjs.playerChoice = nil
    end

    if self.sceneObjs and self.sceneObjs.nextButton then
        local nextButton = self.sceneObjs.nextButton
        transition.cancel(nextButton)
        nextButton.isVisible = false
        nextButton.alpha = 0
        if nextButton.setEnabled then
            nextButton:setEnabled(false)
        end
    end

    self:bringToFront(self.choiceGroup)
    self:showButtons(self.buttons)
end

function ChoiceBase:_hideChoiceButtons(callback)
    callback()

    if self.sceneObjs and self.sceneObjs.nextButton then
        local nextButton = self.sceneObjs.nextButton
        transition.cancel(nextButton)
        nextButton.isVisible = false
        nextButton.alpha = 0
        if nextButton.setEnabled then
            nextButton:setEnabled(false)
        end
    end

    self:hideButtons(self.buttons)
end

function ChoiceBase:cleanup()
    if self.buttons then
        self:removeButtons(self.buttons)
        self.buttons = {}
    end

    if self.choiceGroup then
        self.choiceGroup:removeSelf()
        self.choiceGroup = nil
    end

    self.sceneObjs = nil
    self.treeController = nil
end

return ChoiceBase
