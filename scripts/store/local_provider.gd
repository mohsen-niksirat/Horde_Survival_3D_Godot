extends RefCounted
## Simulated billing provider.
##
## Mirrors the shape of a real storefront SDK: `purchase(item_id, callback)`
## and the callback fires with (item_id, ok, reason). It always succeeds, so
## the store flow is exercisable on desktop, in CI, and in headless tests
## without Bazaar/Myket/Play binaries present.
##
## A real provider replaces this and keeps the same callback contract.

## When false the next purchase reports failure — used by tests to cover
## the cancelled/failed path.
var succeed: bool = true
var failure_reason: String = "Payment cancelled."
## Records what was requested, for assertion in tests.
var requests: Array = []

func purchase(item_id: String, callback: Callable) -> void:
	requests.append(item_id)
	var ok := succeed
	var reason := "" if ok else failure_reason
	# Synchronous on purpose: this provider exists so the flow is testable
	# headless. A real storefront SDK resolves asynchronously later and then
	# calls the same callback — StoreManager must not assume either timing.
	callback.call(item_id, ok, reason)
