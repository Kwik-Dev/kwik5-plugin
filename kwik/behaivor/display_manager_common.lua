-------------------------------------------------------------------------------
-- Shared Display Manager Helpers
-- Reusable display manager implementation for BTree scenes
-------------------------------------------------------------------------------
local widget = require("widget")

local DisplayManagerCommon = {}

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, nestedValue in pairs(value) do
        copy[key] = deepCopy(nestedValue)
    end
    return copy
end

local function withDefaults(params, defaults)
    local merged = deepCopy(defaults or {})
    if params then
        for key, value in pairs(params) do
            merged[key] = value
        end
    end
    return merged
end

local function ensureColorComponents(color, default)
    color = color or default
    local r = color[1] or default[1]
    local g = color[2] or default[2]
    local b = color[3] or default[3]
    local a = color[4] or default[4]
    return r, g, b, a
end

local function resolveDialogueConfig(config)
    local defaultConfig = {
        fontMultiplier = 1,
        minFontSize = 12,
        autoButtonWidth = false,
        defaultButtonWidth = 120,
        buttonPadding = 22,
        useButtonFontSize = false,
        buttonReservedPadding = 40,
        leftPadding = 30,
        rightPadding = 30,
        minTextWidth = 150,
    }

    return withDefaults(config or {}, defaultConfig)
end

local function getGroupWorldScale(group)
    local scaleX, scaleY = 1, 1
    local current = group
    while current do
        local sx = current.xScale
        local sy = current.yScale
        if type(sx) == "number" and sx ~= 0 then
            scaleX = scaleX * sx
        end
        if type(sy) == "number" and sy ~= 0 then
            scaleY = scaleY * sy
        end
        current = current.parent
    end
    return scaleX, scaleY
end

function DisplayManagerCommon.new(config)
    local managerConfig = config or {}
    local dialogueConfig = resolveDialogueConfig(managerConfig.dialogue)

    local M = {}

    M.missingFiles = {}
    M.missingFileCount = 0
    M.missingFileTextObjects = {}
    M.missingFilesUIGroup = nil
    M.missingFilesUpdateTimer = nil

    function M.newImageRect(...)
        local args = {...}
        local parent, filename, baseDir, width, height

        if type(args[1]) == "userdata" or type(args[1]) == "table" then
            parent = args[1]
            filename = args[2]
            if type(args[3]) == "number" then
                width = args[3]
                height = args[4]
            else
                baseDir = args[3]
                width = args[4]
                height = args[5]
            end
        else
            filename = args[1]
            if type(args[2]) == "number" then
                width = args[2]
                height = args[3]
            else
                baseDir = args[2]
                width = args[3]
                height = args[4]
            end
        end

        local img
        if parent then
            if baseDir then
                img = display.newImageRect(parent, filename, baseDir, width, height)
            else
                img = display.newImageRect(parent, filename, width, height)
            end
        else
            if baseDir then
                img = display.newImageRect(filename, baseDir, width, height)
            else
                img = display.newImageRect(filename, width, height)
            end
        end

        if img == nil then
            print("Image failed to load. Filename:", filename, "Type:", type(filename))

            local placeholderText = "missing"
            if filename and type(filename) == "string" then
                placeholderText = filename:match("([^/]+)$") or filename
                print("Extracted placeholder text:", placeholderText)
            else
                print("Filename is nil or not a string, using 'missing'")
            end

            M.missingFileCount = M.missingFileCount + 1
            local fileIndex = M.missingFileCount
            table.insert(M.missingFiles, placeholderText)

            width = tonumber(width) or 100
            height = tonumber(height) or 100

            local placeholderGroup
            if parent then
                placeholderGroup = display.newGroup()
                parent:insert(placeholderGroup)
            else
                placeholderGroup = display.newGroup()
            end

            local rect = display.newRect(placeholderGroup, 0, 0, width, height)
            rect:setFillColor(1, 0, 0, 0.3)
            rect.alpha = 0.5

            local indexText = display.newText({
                parent = placeholderGroup,
                text = tostring(fileIndex),
                x = 0,
                y = 0,
                font = native.systemFontBold,
                fontSize = 24
            })
            indexText:setFillColor(1, 1, 0)

            placeholderGroup._missingFileIndex = fileIndex
            placeholderGroup._missingFileName = placeholderText

            img = placeholderGroup

            print("Created placeholder #" .. fileIndex .. " for missing file: " .. placeholderText)
            print("Placeholder dimensions: width=" .. tostring(width) .. ", height=" .. tostring(height))
        end

        return img
    end

    function M.createSceneLayers(parentGroup)
        local background = display.newGroup()
        local characters = display.newGroup()
        local ui = display.newGroup()

        parentGroup:insert(background)
        parentGroup:insert(characters)
        parentGroup:insert(ui)

        return {
            background = background,
            characters = characters,
            ui = ui,
        }
    end

    function M.createBackgroundLayer(group, params)
        local defaultWidth = display.actualContentWidth or display.contentWidth or 320
        local defaultHeight = display.actualContentHeight or display.contentHeight or 480
        local centerX = display.contentCenterX or (defaultWidth * 0.5)
        local centerY = display.contentCenterY or (defaultHeight * 0.5)

        local defaults = {
            width = defaultWidth,
            height = defaultHeight,
            x = centerX,
            y = centerY,
            vignette = true,
            vignetteX = centerX,
            vignetteY = centerY,
            vignetteWidth = defaultWidth,
            vignetteHeight = defaultHeight,
            vignetteColor = {0, 0, 0, 0.3},
        }

        local opts = withDefaults(params, defaults)
        local width = opts.width
        local height = opts.height
        local bgImage

        if opts.image then
            bgImage = M.newImageRect(group, opts.image, width, height)
            bgImage.x = opts.x
            bgImage.y = opts.y
        end

        local vignette
        if opts.vignette ~= false then
            local vx = opts.vignetteX or opts.x
            local vy = opts.vignetteY or opts.y
            local vw = opts.vignetteWidth or width
            local vh = opts.vignetteHeight or height
            vignette = display.newRect(group, vx, vy, vw, vh)
            local r, g, b, a = ensureColorComponents(opts.vignetteColor, defaults.vignetteColor)
            vignette:setFillColor(r, g, b, a)
        end

        return {
            background = bgImage,
            vignette = vignette,
        }
    end

    function M.createDialogueInterface(uiGroup, params)
        local contentWidth = display.actualContentWidth or display.contentWidth or 320
        local contentHeight = display.actualContentHeight or display.contentHeight or 480
        local centerX = display.contentCenterX or (contentWidth * 0.5)

        local defaults = {
            width = 1000,
            height = 120,
            x = centerX,
            y = contentHeight - 60,
            cornerRadius = 10,
            fillColor = {0, 0, 0, 0.8},
            strokeWidth = 2,
            strokeColor = {0.5, 0.3, 0.1, 1},
            initialText = "",
            font = native.systemFont,
            fontSize = 24,
            align = "left",
            textColor = {1, 1, 1, 1},
            buttonLabel = "Next",
            buttonShape = "roundedRect",
            buttonWidth = dialogueConfig.defaultButtonWidth,
            buttonHeight = 50,
            buttonCornerRadius = 10,
            buttonFillColor = { default = {0.2, 0.5, 0.2, 1}, over = {0.3, 0.6, 0.3, 1} },
            buttonLabelColor = { default = {1, 1, 1}, over = {0.8, 0.8, 0.8} },
            buttonPadding = dialogueConfig.buttonPadding,
            onRelease = function() end,
            buttonX = contentWidth - 100,
            buttonY = contentHeight - 60,
            buttonVisible = false,
        }

        local opts = withDefaults(params, defaults)

        local groupScaleX, groupScaleY = getGroupWorldScale(uiGroup)
        local invScaleX = (groupScaleX ~= 0) and (1 / groupScaleX) or 1
        local invScaleY = (groupScaleY ~= 0) and (1 / groupScaleY) or 1
        local invScaleUniform = math.min(math.abs(invScaleX), math.abs(invScaleY))

        if math.abs(groupScaleX - 1) > 0.001 or math.abs(groupScaleY - 1) > 0.001 then
            local localX, localY = uiGroup:contentToLocal(opts.x, opts.y)
            local localButtonX, localButtonY = uiGroup:contentToLocal(opts.buttonX, opts.buttonY)
            opts.x = localX
            opts.y = localY
            opts.width = opts.width * math.abs(invScaleX)
            opts.height = opts.height * math.abs(invScaleY)
            opts.cornerRadius = opts.cornerRadius * invScaleUniform
            opts.strokeWidth = opts.strokeWidth * invScaleUniform
            opts.fontSize = opts.fontSize * invScaleUniform
            opts.buttonX = localButtonX
            opts.buttonY = localButtonY
            opts.buttonWidth = opts.buttonWidth * math.abs(invScaleX)
            opts.buttonHeight = opts.buttonHeight * math.abs(invScaleY)
            opts.buttonCornerRadius = opts.buttonCornerRadius * invScaleUniform
            if opts.textX then
                local localTextX, _ = uiGroup:contentToLocal(opts.textX, opts.y)
                opts.textX = localTextX
            end
            if opts.textY then
                local _, localTextY = uiGroup:contentToLocal(opts.x, opts.textY)
                opts.textY = localTextY
            end
            if opts.textWidth then
                opts.textWidth = opts.textWidth * math.abs(invScaleX)
            end
            if opts.textHeight then
                opts.textHeight = opts.textHeight * math.abs(invScaleY)
            end
        end

        local box = display.newRoundedRect(
            uiGroup,
            opts.x,
            opts.y,
            opts.width,
            opts.height,
            opts.cornerRadius
        )
        local fr, fg, fb, fa = ensureColorComponents(opts.fillColor, defaults.fillColor)
        box:setFillColor(fr, fg, fb, fa)

        box.strokeWidth = opts.strokeWidth
        if box.strokeWidth > 0 then
            local sr, sg, sb, sa = ensureColorComponents(opts.strokeColor, defaults.strokeColor)
            box:setStrokeColor(sr, sg, sb, sa)
        end

        local labelFontSize = opts.buttonFontSize or math.max(opts.buttonHeight * 0.5, 14)
        local resolvedButtonWidth = opts.buttonWidth

        if dialogueConfig.autoButtonWidth then
            local buttonLabelText = opts.buttonLabel or ""
            local buttonFontName = opts.buttonFont or opts.font or native.systemFontBold
            local measuredButtonLabelSize = display.newText({
                text = buttonLabelText,
                font = buttonFontName,
                fontSize = labelFontSize
            })
            local buttonLabelWidth = measuredButtonLabelSize and measuredButtonLabelSize.width or 0
            if measuredButtonLabelSize then
                measuredButtonLabelSize:removeSelf()
            end
            local buttonPadding = opts.buttonPadding or dialogueConfig.buttonPadding
            resolvedButtonWidth = opts.buttonWidth or math.ceil(buttonLabelWidth + buttonPadding)
        end

        local buttonReservedSpace = (resolvedButtonWidth or 120) + dialogueConfig.buttonReservedPadding
        local leftPadding = dialogueConfig.leftPadding
        local rightPadding = dialogueConfig.rightPadding
        local availableWidth = opts.width - buttonReservedSpace - leftPadding - rightPadding
        local textWidth = opts.textWidth or math.max(availableWidth, dialogueConfig.minTextWidth)
        local textX = opts.textX or (box.x - opts.width / 2 + leftPadding + textWidth / 2)
        local dialogueFontSize = math.max(dialogueConfig.minFontSize, opts.fontSize * dialogueConfig.fontMultiplier)

        local text = display.newText({
            parent = uiGroup,
            text = opts.initialText,
            x = textX,
            y = opts.textY or box.y,
            width = textWidth,
            height = opts.textHeight or (opts.height - 20),
            font = opts.font,
            fontSize = dialogueFontSize,
            align = opts.align,
        })
        local tr, tg, tb, ta = ensureColorComponents(opts.textColor, defaults.textColor)
        text:setFillColor(tr, tg, tb, ta)

        local buttonOptions = {
            label = opts.buttonLabel,
            shape = opts.buttonShape,
            width = resolvedButtonWidth,
            height = opts.buttonHeight,
            cornerRadius = opts.buttonCornerRadius,
            fillColor = opts.buttonFillColor,
            labelColor = opts.buttonLabelColor,
            onRelease = opts.onRelease,
        }

        if dialogueConfig.useButtonFontSize then
            buttonOptions.fontSize = labelFontSize
        end

        local button = widget.newButton(buttonOptions)
        button.x = opts.buttonX
        button.y = opts.buttonY
        uiGroup:insert(button)
        button.isVisible = opts.buttonVisible

        return {
            container = box,
            dialogueText = text,
            nextButton = button,
        }
    end

    function M.updateMissingFilesUI()
        if not M.missingFilesUIGroup then
            return
        end

        for _, textObj in ipairs(M.missingFileTextObjects) do
            if textObj and textObj.removeSelf then
                textObj:removeSelf()
            end
        end
        M.missingFileTextObjects = {}

        local visibleMissing = {}
        local function findVisiblePlaceholders(group)
            if not group or group.numChildren == nil then
                return
            end

            for i = 1, group.numChildren do
                local child = group[i]
                if child._missingFileIndex and child.isVisible then
                    local isParentVisible = true
                    local parent = child.parent
                    while parent do
                        if parent.isVisible == false then
                            isParentVisible = false
                            break
                        end
                        parent = parent.parent
                    end

                    if isParentVisible then
                        table.insert(visibleMissing, {
                            index = child._missingFileIndex,
                            filename = child._missingFileName
                        })
                    end
                end

                if child.numChildren then
                    findVisiblePlaceholders(child)
                end
            end
        end

        findVisiblePlaceholders(display.getCurrentStage())
        table.sort(visibleMissing, function(a, b) return a.index < b.index end)

        local leftMargin = 20
        local topMargin = 50
        local lineHeight = 25
        local textWidth = 280

        for i, item in ipairs(visibleMissing) do
            local posY = topMargin + (i - 1) * lineHeight

            local textObj = display.newText({
                parent = M.missingFilesUIGroup,
                text = item.index .. ". " .. item.filename,
                x = leftMargin,
                y = posY,
                width = textWidth,
                font = native.systemFontBold,
                fontSize = 14,
                align = "left"
            })
            textObj:setFillColor(0, 1, 0)
            textObj.anchorX = 0

            table.insert(M.missingFileTextObjects, textObj)
        end

        if M.missingFilesUIGroup then
            M.missingFilesUIGroup:toFront()
        end
    end

    function M.initMissingFilesUI(parentGroup)
        if M.missingFilesUIGroup then
            M.missingFilesUIGroup:removeSelf()
        end

        M.missingFilesUIGroup = display.newGroup()
        if parentGroup then
            parentGroup:insert(M.missingFilesUIGroup)
        end

        M.missingFilesUIGroup:toFront()

        print("Missing files UI layer initialized")

        if M.missingFilesUpdateTimer then
            timer.cancel(M.missingFilesUpdateTimer)
        end

        M.missingFilesUpdateTimer = timer.performWithDelay(500, function()
            M.updateMissingFilesUI()
        end, 0)

        M.updateMissingFilesUI()
    end

    function M.getMissingFiles()
        return M.missingFiles
    end

    function M.getMissingFileCount()
        return M.missingFileCount
    end

    function M.clearMissingFiles()
        if M.missingFilesUpdateTimer then
            timer.cancel(M.missingFilesUpdateTimer)
            M.missingFilesUpdateTimer = nil
        end

        for _, textObj in ipairs(M.missingFileTextObjects) do
            if textObj and textObj.removeSelf then
                textObj:removeSelf()
            end
        end

        M.missingFiles = {}
        M.missingFileCount = 0
        M.missingFileTextObjects = {}
    end

    function M.printMissingFilesSummary()
        if M.missingFileCount > 0 then
            print("\n=== MISSING FILES SUMMARY ===")
            print("Total missing files: " .. M.missingFileCount)
            for i, filename in ipairs(M.missingFiles) do
                print(i .. ". " .. filename)
            end
            print("=============================\n")
        else
            print("No missing files detected.")
        end
    end

    return M
end

return DisplayManagerCommon
