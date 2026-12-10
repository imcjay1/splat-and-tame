--!strict
-- Retry with exponential backoff. Pure: the wait function is passed in (task.wait on Roblox).

local Retry = {}

-- Calls fn until it returns (true, value) or attempts run out. fn returns (ok, valueOrError).
-- A non-retryable result: fn returns (false, err) with err == "Fatal"-prefixed string to stop early.
function Retry.run(attempts: number, baseDelay: number, wait: (number) -> any, fn: () -> (boolean, any)): (boolean, any)
	local lastErr: any = "no attempts"
	for i = 1, attempts do
		local ok, res = fn()
		if ok then
			return true, res
		end
		lastErr = res
		if type(res) == "string" and string.sub(res, 1, 5) == "Fatal" then
			return false, res
		end
		if i < attempts then
			wait(baseDelay * 2 ^ (i - 1))
		end
	end
	return false, lastErr
end

return Retry
