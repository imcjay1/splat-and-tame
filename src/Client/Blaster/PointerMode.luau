--!strict
-- feel11 (Cameron 18:17: "cursor still going underneath all the UI"). Pure rules for the PC pointer while the blaster
-- is live. No Roblox types, so Lune tests it.
--  * The crosshair has its own ScreenGui at the top of every DisplayOrder in the game (Reticle, DISPLAY_ORDER), so
--    nothing ever draws over it.
--  * Over anything you can click (a button, a text box, an Active frame such as a panel or card), the crosshair
--    hides and the system arrow comes back, so the HUD and panels read as clickable and the pointer is never "under".

local PointerMode = {}

PointerMode.DISPLAY_ORDER = 2000 -- above the intro splash (1001) and every game ScreenGui (tests/feel11_pointer)
PointerMode.PROBE_HZ = 15 -- how often the GUI under the pointer is checked

local CLICKABLE = { TextButton = true, ImageButton = true, TextBox = true } :: { [string]: boolean }

-- One GUI object under the pointer: its class, whether it is Active (sinks input) and visible, and whether it
-- belongs to the crosshair's own gui (ignored).
export type Hit = { className: string, active: boolean, visible: boolean, own: boolean? }

function PointerMode.overUi(hits: { Hit }): boolean
	for _, h in hits do
		if h.visible and not h.own and (CLICKABLE[h.className] or h.active) then
			return true
		end
	end
	return false
end

-- show: the blaster is live; mouse: the last input was the mouse; locked: the mouse is locked to the centre (shift
-- lock, first person); overUi: from overUi(). Returns whether to draw the crosshair and whether the arrow is on.
function PointerMode.decide(show: boolean, mouse: boolean, locked: boolean, overUi: boolean): (boolean, boolean)
	if not show then
		return false, true
	end
	if mouse and not locked and overUi then
		return false, true
	end
	return true, not (mouse and not locked)
end

return PointerMode
