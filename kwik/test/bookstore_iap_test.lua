-- A purchase must hand the app the store's transaction (model C, A1).
--
-- Runs headless: `lua kwik/test/bookstore_iap_test.lua` (Lua 5.1 or newer). It stubs
-- `store`, `iap_badger`, `Runtime` and the spinner, loads the real controller, and drives the
-- paths a project cannot drive offline. Failure prints the expectation and exits 1.

package.path = "kwik/?.lua;kwik/?/init.lua;" .. package.path

local function fail(msg)
    io.write("FAIL  " .. msg .. "\n")
    os.exit(1)
end

local events, saves = {}, 0
local inventory = {}

kwikGlobal = { ROOT = "kwik." }
package.loaded["kwik.components.bookstore.view.spinner"] = {
    new = function()
        return {
            show = function() end,
            remove = function() end,
            updateText = function() end,
        }
    end,
}
package.loaded["store"] = { canMakePurchases = true, restore = function() end }

local pendingListener
package.loaded["iap_badger"] = {
    init = function() end,
    purchase = function(productName, listener)
        pendingListener = listener
    end,
    restore = function(_, listener)
        pendingListener = listener
    end,
    saveInventory = function() saves = saves + 1 end,
    setInventoryValue = function(name, value) inventory[name] = value end,
    removeInventoryValue = function(name) inventory[name] = nil end,
    getInventoryValue = function(name) return inventory[name] end,
    getStoreName = function() return "simulator" end,
}

Runtime = {
    dispatchEvent = function(_, event) events[#events + 1] = event end,
    addEventListener = function() end,
    removeEventListener = function() end,
}

local IAP = require("components.bookstore.controller.IAP")
IAP:init("catalog01", { products = {}, inventoryItems = {} }, nil, function() end, function() end, true)

local function fire(...)
    events = {}
    pendingListener(...)
    return events
end

-- The plugin hands iap_badger its listeners; arming one is what a tap on a book does.
local function arm(kind)
    if kind == "restore" then
        IAP.restorePurchases()
    else
        IAP.buyBook({ target = { selectedBook = "bookOne" } })
    end
end

-- 1. a purchase with a transaction exposes it on the event, once, and still saves the inventory
local txn = {
    productIdentifier = "bookOne",
    receipt = "base64-receipt",
    signature = "sig",
    identifier = "txn-1",
    originalIdentifier = "",
    userId = "u_8f21",
    state = "purchased",
}
IAP.setInventoryValue("unlock_bookOne")
arm("purchase")
local got = fire("bookOne", txn)
if #got ~= 1 then fail("a purchase dispatched " .. #got .. " events, expected 1") end
if got[1].product ~= "bookOne" then fail("event.product is " .. tostring(got[1].product)) end
if got[1].actionType ~= "purchase" then fail("event.actionType is " .. tostring(got[1].actionType)) end
if got[1].transaction ~= txn then fail("event.transaction did not carry the store's transaction") end
if got[1].transaction.identifier ~= "txn-1" then fail("transaction.identifier was dropped") end
if got[1].transaction.userId ~= "u_8f21" then fail("transaction.userId was dropped") end
if IAP.lastTransaction ~= txn then fail("IAP.lastTransaction does not hold the transaction") end
if saves ~= 1 then fail("iap.saveInventory() ran " .. saves .. " times, expected 1") end
if IAP.getInventoryValue("unlock_bookOne") ~= true then fail("the inventory value changed") end

-- 2. a listener that is handed only a product name (an older iap_badger, or a store that
--    returns nothing extra) must behave exactly as before
arm("purchase")
got = fire("bookOne")
if #got ~= 1 then fail("a one-argument purchase dispatched " .. #got .. " events") end
if got[1].transaction ~= nil then fail("event.transaction should be nil without a transaction") end
if got[1].product ~= "bookOne" then fail("one-argument purchase lost event.product") end
if IAP.getInventoryValue("unlock_bookOne") ~= true then fail("one-argument purchase disturbed the inventory") end

-- 3. a restore carries a transaction too, and marks itself as a restore
local restored = { productIdentifier = "bookOne", identifier = "txn-1", originalIdentifier = "txn-1", state = "restored" }
arm("restore")
got = fire("bookOne", restored)
if #got ~= 1 then fail("a restore dispatched " .. #got .. " events") end
if got[1].actionType ~= "restore" then fail("a restore event says actionType=" .. tostring(got[1].actionType)) end
if got[1].transaction ~= restored then fail("a restore did not carry the transaction") end

-- 4. a restore-progress event (no productIdentifier) is not passed off as a transaction
arm("restore")
got = fire("bookOne", { firstRestoreCallback = true })
if got[1].transaction ~= nil then fail("a restore-progress event was forwarded as a transaction") end

print("ok    4 groups: purchase carries the transaction · one-arg purchase unchanged · " ..
      "restore carries it · restore-progress does not")
