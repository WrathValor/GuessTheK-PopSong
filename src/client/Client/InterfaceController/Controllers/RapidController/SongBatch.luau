--| SongBatch
-- The songs of a solo run (Rapid Fire, Encore Run) on this client: what the server has sent
-- (Songs, by slot) and their clips (Snips, by slot). The clips load AHEAD at a time past the one
-- playing. A clip that fails to load (Snippet.Failed: "FetchFailed" or "NotLoaded") is reported
-- with RapidRemote "Swap", and the server's "Swapped" puts a new song in its slot (Replace),
-- whose clip loads in turn. Each slot is reported once per song.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Snippet = require(script.Parent.Parent.GameController.Snippet)

local RapidRemote = Bridgenet.ReferenceBridge("RapidRemote")

local SongBatch = {}
SongBatch.__index = SongBatch

function SongBatch.new(ahead: number)
	local self = setmetatable({}, SongBatch)
	self.Ahead = ahead
	self.Songs = {} :: { [number]: any }
	self.Snips = {} :: { [number]: any }
	self._asked = {} :: { [number]: any } -- slot → the song whose clip was reported
	return self
end

-- new songs from the server
function SongBatch:Add(songs: { any }?)
	for _, s in songs or {} do
		self.Songs[s.Index] = s
	end
end

-- loads the clips from slot `from` to AHEAD past it, and watches each one load
function SongBatch:Preload(from: number)
	for i = math.max(1, from), from + self.Ahead do
		local s = self.Songs[i]
		if s and not self.Snips[i] then
			local snip = Snippet.new(s.Clip, "Song")
			self.Snips[i] = snip
			task.spawn(function()
				snip:WaitReady()
				if snip.Failed and self.Snips[i] == snip and self._asked[i] ~= s then
					self._asked[i] = s
					RapidRemote:Fire({ Action = "Swap", Index = i, Reason = snip.Failed })
				end
			end)
		end
	end
end

-- the server's new song for a slot: the old clip goes, the new one starts loading
function SongBatch:Replace(song)
	local i = song.Index
	local old = self.Snips[i]
	if old then
		old:Destroy()
		self.Snips[i] = nil
	end
	self.Songs[i] = song
	local snip = Snippet.new(song.Clip, "Song")
	self.Snips[i] = snip
	task.spawn(function()
		snip:WaitReady()
		if snip.Failed and self.Snips[i] == snip and self._asked[i] ~= song then
			self._asked[i] = song
			RapidRemote:Fire({ Action = "Swap", Index = i, Reason = snip.Failed })
		end
	end)
end

-- waits until slot i's clip can play: loaded, or swapped and the new one loaded (gives up
-- after `timeout` seconds)
function SongBatch:WaitReady(i: number, timeout: number)
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		local snip = self.Snips[i]
		if snip and snip.Sound and snip.Sound.IsLoaded then
			return
		end
		task.wait(0.1)
	end
end

-- drops slot i's clip (fading it out over `fade` seconds)
function SongBatch:Drop(i: number, fade: number?)
	local snip = self.Snips[i]
	if snip then
		if fade then
			snip:FadeAndDestroy(fade)
		else
			snip:Destroy()
		end
		self.Snips[i] = nil
	end
end

function SongBatch:Clear(fade: number?)
	for i in self.Snips do
		self:Drop(i, fade)
	end
	table.clear(self.Songs)
	table.clear(self._asked)
end

return SongBatch
