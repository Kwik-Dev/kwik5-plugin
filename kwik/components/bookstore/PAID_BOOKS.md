# Paid books: what the plugin hands you

The manual's [Store Purchases, Verified](https://kwiksher.com/cloud-sandbox/reference/advanced/bookstore/paid_iap/)
is the design (model C). This file is only the plugin's side of it: the surface, and what it costs.

## A purchase carries the store's transaction

`iap_badger` calls its purchase listener as `listener(productName, transaction)`
(`lua_modules/iap_badger.lua:1244`), where the transaction is its copy of the store's
(`:1021`): `productIdentifier`, `receipt`, `signature`, `identifier`, `date`,
`originalReceipt`, `originalIdentifier`, `originalDate`, `userId`, `state`.

The plugin forwards it, unchanged, on the event it already fired:

```lua
Runtime:addEventListener("command:purchaseCompleted", function(event)
  if event.actionType == "purchase" and event.transaction then
    -- POST event.transaction to your entitlement service; it verifies, you get a token
  end
end)
```

- `event.transaction` — the store's transaction, or `nil` if the store passed none.
- `event.actionType` — `"purchase"` or `"restore"`. A restore event carries the transaction too
  (state `"restored"`); the restore *progress* callback (no `productIdentifier`) does not.
- `iap_badger` — also available as `IAP.lastTransaction` for code that cannot add a listener.

Nothing else changed. `IAP.getInventoryValue("unlock_" .. name)`, the purchase alert, the spinner and
the download the store starts are exactly what they were when nothing listens; that is what the
spec in `kwik/test/bookstore_iap_test.lua` pins down:

```bash
lua kwik/test/bookstore_iap_test.lua
```

## What the plugin still does not do

- It stores the transaction nowhere on the device and sends it nowhere. A1 in the manual is now
  satisfied; A2 (an identity), A3 (the POST) and A4 (caching the token) are the project's, or the
  sample's `App/entitlement.lua`.
- It never sees `AUTH_SECRET`. The token the project holds is a signature with an expiry; the gate
  checks it (the Worker in `cloudflare/`), and `book.auth(book)` is how it is sent.
