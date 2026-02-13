local M = {}

local selectors
local UI
local bookTable
local pageTable
local layerTable
local variableTable = require("editor.variable.variableTable")

local bookName = "snowman" -- "bookTest01"
local pageName = "page2"
local listbox = require("editor.replacement.listbox")
local listPropsTable = require("editor.replacement.listPropsTable")

local helper = require("test.helper")
local classProps = require("editor.parts.classProps")
local assetTable = require("editor.asset.assetTable")
local listButtons = require("editor.replacement.listButtons")
local libUtil = require("lib.util")
local util = require("editor.util")
local json = require("json")
--local actionTable = require("editor.action.actionTable")
local actionbox = require("editor.parts.actionbox")
local actionTable = require("editor.action.actionTable")
local actionboxButtonContext = require("editor.parts.buttonContext")
local actionCommandPropsTable = require("editor.action.actionCommandPropsTable")
local actionCommandButtons = require("editor.action.actionCommandButtons")
local actionButtons = require("editor.action.buttons")
--
local picker = require("editor.picker.name")


function M.init(props)
  selectors = props.selectors
  UI = props.UI
  bookTable = props.bookTable
  pageTable = props.pageTable
  layerTable = props.layerTable
  --
  props.variableTable = variableTable
  helper.init(props)

end

function M.suite_setup()
  selectors.projectPageSelector:show()
  selectors.projectPageSelector:onClick(true)
  pageTable.commandHandler({page="page2"},nil,  true)
  selectors.componentSelector.iconHander()
  selectors.componentSelector:onClick(true, "layerTable")
end

function M.setup()
end

function M.teardown()
end

function M.test_editLayerProps()
  local name = "snowman"

  layerTable.altDown = true
  helper.selectLayer(name) -- right click
  layerTable.altDown = false

end

return M
