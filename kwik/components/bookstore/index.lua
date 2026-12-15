local M = {}
--
local pageCommand = require("components.bookstore.controller.pageCommand")
local model = require("components.bookstore.model.base")
--
model.debug = true
model.URL = "http://localhost:8080/bookshop/"
-- model.URL = nil means simple IAP store without network download
-- downloadBtn, savingTxt won'T be used. You don't need to create them.
----------
model.TOC           = "bookTOC"
model.LIBRARY_PAGES = {en = "components.library"}
model.DIALOG_PAGES  = {en = "components.dialog"}
--
model.name = "catalog01"
--
model.books = {
  bookFree = {
    name         = "bookFree",
    versions     = {},
    titles       = {en="bookOne"},
    descriptions = {en="desc"},
    isFree       = true,
    isOnlineImg  = true,
    isDownloadable = true,
    image        = "App/bookFree/assets/images/page1/bg.png",
    productNames = {apple = "bookFree", google = "bookFree", amazon = "bookFree"},
  },
  bookOne = {
    name         = "bookOne",
    versions     = {},
    titles       = {en="bookOne"},
    descriptions = {en="desc"},
    isFree       = false,
    isOnlineImg  = true, -- true
    isDownloadable = true, -- true
    image        = "App/bookOne/assets/images/page1/bg.png",
    productNames = {apple = "bookOne", google = "bookOne", amazon = "bookOne"},
    -- Gating (issue #61), all three optional and all three nil here, so this book is fetched
    -- from model.URL with no headers like every other book in this example:
    --
    -- url     = "https://media.example.com/bookshop/",   -- this book's own bookshop
    -- headers = { Authorization = "Bearer <token>" },    -- static, never send this in a shipped app
    -- auth    = function(book)                          -- per fetch: called again after a 403
    --   return { Authorization = "Bearer " .. mint(book) }
    -- end,
  }
}
--
model.purchaseAlertMessages = {en="Your purchase was successful"}
model.restoreAlertMessages  = {en="Your items are being restored"}
model.downloadErrorMessages = {en="Check network alive to download the content"}
model.descriptions = {en=""}
model.titles = {en=""}

--
model.gotoSceneEffect = "slideRight"
model.showOverlayEffect = "slideBottom"

--
M.new = function()
  return pageCommand.newBookstore(model)
end
--
M.model = model
--
return M
