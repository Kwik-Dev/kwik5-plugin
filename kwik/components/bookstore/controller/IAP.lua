local M = {}
--
local store = require("store")
local iap = require("iap_badger")
local spinner = require(kwikGlobal.ROOT.."components.bookstore.view.spinner").new()
--
--Called when any purchase fails
local function failedListener()
    --If the spinner is on screen, remove it
    spinner:remove()
    if M.failedListener then
        M.failedListener()
    end
end
--
-- !!! Please edit salt and deugMode for device build !!!
--
function M:init(name, catalogue, restoreAlert, purchaseAlert, errorListener, debug)
    -- print(debug.traceback(""))
    self.restoreAlert  = restoreAlert
    self.purchaseAlert = purchaseAlert
    self.failedListener = errorListener
    -- only once
    if self.catalogue == nil then
        self.catalogue     = catalogue
    self.debug         = debug
    local iapOptions = {
        catalogue         = catalogue,
        filename          = name ..".txt",
        --Salt for the hashing algorithm
        salt              = name.." something tr1cky to gue55!",
            failedListener    = failedListener,
            cancelledListener = failedListener,
        --Once the product has been purchased, it will remain in the inventory.  Uncomment the following line
        --to test the purchase functions again in future.  It's also useful for testing restore purchases.
        --doNotLoadInventory=true,
        debugMode        = debug,
    }
    iap.init(iapOptions)
    end
end

---------------------------------
--
-- Making purchases
--
---------------------------------
--Called when the relevant app store has completed the purchase.
--
-- iap_badger calls a purchase listener as `listener(productName, transaction)`
-- (lua_modules/iap_badger.lua:1244), where `transaction` is its copy of the store's transaction
-- (:1021): productIdentifier, receipt, signature, identifier, date, originalReceipt,
-- originalIdentifier, originalDate, userId, state. The plugin used to take only the first
-- argument, so a project that wants a server to verify the purchase had nothing to send (A1 in
-- docs/bookstore/paid_iap). It is forwarded verbatim now, both on the event and as
-- `IAP.lastTransaction` for code that cannot add an event listener.
--
-- Nothing changes if nothing listens: the inventory, the alert and the download flow are exactly
-- what they were, and `transaction` is nil if a store (or an old iap_badger) passes only one.
local function purchaseListener( product, transaction )
    spinner:remove()
    M.lastTransaction = transaction
    Runtime:dispatchEvent({
        name = "command:purchaseCompleted",
        product = product,
        transaction = transaction,
        actionType = "purchase",
    })
    iap.saveInventory()
    if M.purchaseAlert then
    M.purchaseAlert(product)
    else
        print("purchaseAlert is empty")
    end
end
--Purchase function
--Most of the code in this function places a spinner on screen to prevent any further user interaction with
--the screen.  The actual code to initiate the purchase is the single line iap.purchase("removeAds"...)
--
function M.buyBook(event)
    print ("IAP buyBook", event.target.selectedBook)
    local selectedBook = event.target.selectedBook
    spinner:show(iap.getStoreName())
    --Tell IAP to initiate a purchase
    iap.purchase(selectedBook, purchaseListener)
    return true
end
---------------------------------
--
-- Restoring purchases
--
---------------------------------
local function restoreListener(productName, event)
    --If this is the first product to be restored, remove the spinner
    --(Not really necessary in a one-product app, but I'll leave this as template
    --code for those of you writing apps with multi-products).
    if (event.firstRestoreCallback) then
        spinner:remove()
        if M.restoreAlert then
          M.restoreAlert()
        else
          print("restore alert is empty")
        end
    end
    --restore action
    if (productName) then
        -- iap_badger's restore callback receives the same transaction table as the purchase one
        -- (state == "restored", lua_modules/iap_badger.lua:1257); anything else it passes here is
        -- the restore-progress event, which carries no receipt and is not forwarded as one.
        local transaction = (type(event) == "table" and event.productIdentifier) and event or nil
        M.lastTransaction = transaction
        Runtime:dispatchEvent({
            name = "command:purchaseCompleted",
            product = productName,
            transaction = transaction,
            actionType = "restore",
        })
    end
    --Save any inventory changes
    iap.saveInventory()
end

--Restore function
--Most of the code in this function places a spinner on screen to prevent any further user interaction with
--the screen.  The actual code to initiate the purchase is the single line iap.restore(false, ...)
function M.restorePurchases()
    spinner:show(iap.getStoreName())
    --Tell IAP to initiate a purchase
    --Use the failedListener from onPurchase, which just clears away the spinner from the screen.
    --You could have a separate function that tells the user "Unable to contact the app store" or
    --similar on a timeout.
    --On the simulator, or in debug mode, this function attempts to restore all of the non-consumable
    --items in the catalogue.
    iap.restore(false, restoreListener, failedListener)
    return true
end

function M.setInventoryValue(inventryItem)
    iap.setInventoryValue(inventryItem, true)
end

function M.removeInventoryValue(inventryItem)
    iap.removeInventoryValue(inventryItem, true)
end

function M.getInventoryValue(inventryItem)
    return iap.getInventoryValue(inventryItem)
end

function M.canMakePurchases()
    return M.debug or store.canMakePurchases
end

function M.restore()
    store.restore()
end
return M