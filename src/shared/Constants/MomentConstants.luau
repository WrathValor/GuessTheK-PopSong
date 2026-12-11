--| MomentConstants
-- Unseal moments (design board "114 · Unseal moments"): a big pull or a finished album is seen by
-- the whole server: a banner for everyone at the top, and a spotlight on the player in the street
-- (Engine/MomentService, InterfaceController/Controllers/MomentsController).
--   Banner     seconds the top banner stays up (one at a time, queued; a One of One jumps the queue)
--   Spotlight  seconds the light cone + sky beam + floating card stay on the player
--   Fireworks  bursts over them (One of One, finished albums: confetti)
--   Cheer      the banner has CHEER (anyone but the player, once each; a heart pops over them)
--   Toast      only a Notify card, no banner and no street effects
-- Pulls from another server (Global) are always a toast.

return table.freeze({
	TIERS = table.freeze({
		fansign = table.freeze({ Toast = true }),
		polaroid = table.freeze({ Banner = 5, Spotlight = 20, Cheer = true }),
		oneofone = table.freeze({ Banner = 7, Spotlight = 30, Fireworks = true, Cheer = true, First = true }),
		album = table.freeze({ Banner = 5, Spotlight = 20, Confetti = true }),
	}),
	-- a cheer is taken for this long after the spotlight ends (the banner can outlast a slow tap)
	CHEER_GRACE = 5,
	-- a finished album's banner shows up to this many of its cards
	ALBUM_CARDS = 4,
	-- the hearts over a player: at most this many at once (a burst of cheers queues)
	HEARTS_MAX = 6,
	-- a cheer that comes in after the player's banner has gone: one toast for them, this long after
	-- the last cheer ("14 people cheered your One of One")
	LATE_TOAST_WAIT = 4,
})
