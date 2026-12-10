--!strict
-- Pure receipt de-duplication for ProcessReceipt. No requires, no Roblox globals.
--
-- Roblox can call ProcessReceipt again for the same PurchaseId (retries, server hops, a slow save),
-- so a grant must happen at most once. Three layers:
--   1. recorded: the profile already holds the PurchaseId (DataService receipts, persisted).
--   2. inFlight: another call for the same id is running right now (the handler yields).
--   3. memory: ids granted this server session, a fallback for when the profile write was not
--      possible (for example the profile released mid-grant). Bounded so it cannot grow forever.

local ReceiptLogic = {}

export type Tracker = {
	inFlight: { [string]: boolean },
	memory: { [string]: boolean },
	order: { string },
	cap: number,
}

function ReceiptLogic.new(cap: number?): Tracker
	return { inFlight = {}, memory = {}, order = {}, cap = cap or 500 }
end

-- "Grant": go ahead (the id is now marked in flight, call finish when done).
-- "AlreadyGranted": reply PurchaseGranted without granting again.
-- "InFlight": another call is working on it; reply NotProcessedYet so Roblox retries later.
function ReceiptLogic.begin(t: Tracker, purchaseId: string, recorded: boolean): string
	if recorded or t.memory[purchaseId] then
		return "AlreadyGranted"
	end
	if t.inFlight[purchaseId] then
		return "InFlight"
	end
	t.inFlight[purchaseId] = true
	return "Grant"
end

-- granted = the grant really happened. A failed grant leaves no trace so a retry can try again.
function ReceiptLogic.finish(t: Tracker, purchaseId: string, granted: boolean)
	t.inFlight[purchaseId] = nil
	if granted and not t.memory[purchaseId] then
		t.memory[purchaseId] = true
		table.insert(t.order, purchaseId)
		while #t.order > t.cap do
			local old = table.remove(t.order, 1)
			if old then
				t.memory[old] = nil
			end
		end
	end
end

return ReceiptLogic
