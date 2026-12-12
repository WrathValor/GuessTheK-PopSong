--| Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

--| Imports
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local InterfaceController = require(script.Parent.InterfaceController)
local CameraController = require(script.Parent.CameraController)
local BackgroundMusic = require(script.Parent.BackgroundMusic)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)

--| Variables
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local DuelRemote = Bridgenet.ReferenceBridge("DuelRemote")

--| DuelController
-- Routes queue/duel packets from the server to the screen controllers, and drives the
-- music (lobby BGM / round selection track / quiet in Song rounds) and the duel camera.
local DuelController = {}

-- Pre-duel info (players, stake) is kept so the round and results screens can use it.
DuelController.Info = nil :: any

local function controller(name: string)
	return InterfaceController:GetController(name)
end

local function call(name: string, method: string, ...)
	local c = controller(name)
	if c and c[method] then
		c[method](c, ...)
	end
end

-- Back to the lobby feel: normal camera, the background playlist carries on where it paused.
local function backToLobby()
	CameraController.Reset()
	BackgroundMusic.Resume()
end

function DuelController.Start()
	QueueRemote:Connect(function(packet)
		local message = packet.Message
		if message == "Queueing" then
			-- (back to an open queue: a walk-on that was running stops)
			call("Queue", "Reset")
			InterfaceController:Open("Queue")
			-- waiting for a rival: the camera shows you on your own stage + mic, the card
			-- steps aside (CameraController.Showcase falls back to the normal camera if it can't)
			if CameraController.Showcase() then
				call("Queue", "ShowAside")
			elseif CameraController.Mode == "WalkOn" then
				CameraController.Reset()
			end
		elseif message == "LeftQueue" then
			-- leaving can happen from the queue or the results screen, or mid-game (a reset
			-- character forfeits: no End packet comes to the one who left)
			local active = InterfaceController.ActiveController
			if active and (active.Name == "Queue" or active.Name == "Results" or active.Name == "PreDuel" or active.Name == "Game") then
				InterfaceController:Close()
			end
			call("SaveStreak", "Hide")
			backToLobby()
		elseif message == "Intermission" then
			call("Queue", "StartIntermission")
			-- rival found: the walk-on shows both players on their own stage + mic while the
			-- countdown runs (it holds the wide shot until the round camera takes over)
			local spots = CameraController.SpotPlayers()
			local running, aLeft = CameraController.WalkOn(function(shot)
				call("Queue", "HighlightWalkOn", shot)
			end)
			if running then
				call("Queue", "ShowWalkOn", spots, aLeft)
			end
		elseif message == "Opponent" then
			call("Queue", "UpdateOpponent", packet.Opponent)
			-- the rival cancelled mid walk-on: back to the waiting shot of you on your stage
			if packet.Opponent == nil and CameraController.Mode == "WalkOn" then
				if CameraController.Showcase() then
					call("Queue", "ShowAside")
				else
					CameraController.Reset()
				end
			end
		elseif message == "Searching" then
			-- PLAY › FIND A RIVAL: looking in the background, free to do anything else meanwhile
			call("HUD", "SetSearch", "Searching", packet.Ghost, packet.Ranked)
		elseif message == "SearchFound" then
			call("HUD", "SetSearch", "Found") -- the queue screen opens right after
		elseif message == "SearchStopped" then
			call("HUD", "SetSearch", "Stopped")
			if packet.Why == "NoRival" then
				call("HUD", "Toast", "No ranked rival near your SP right now · try again soon, or play Casual")
			elseif packet.Why == "NoSeason" then
				call("HUD", "Toast", "Ranked opens when the season starts")
			elseif packet.Why == "Switched" then
				call("HUD", "Toast", "Duel search stopped · looking for a race instead")
			end
		elseif message == "GuessDrop" then
			-- right answers dropped a pack ticket (Engine/GuessDrops): it's in the wallet already
			local n = packet.Tickets or 1
			local body = if packet.Capped
				then "That's today's last guess drop. More tomorrow!"
				else `Every {packet.Every or 10} right answers drops one. Next: {packet.Progress or 0} / {packet.Every or 10}`
			Notify.Show("Success", if n == 1 then "Guess drop! +1 pack ticket" else `Guess drop! +{n} pack tickets`, body, {
				Duration = 5,
				Action = "Open packs",
				OnAction = function()
					InterfaceController:Open("Albums", { Page = "Shop" })
				end,
			})
		elseif message == "StagesBusy" then
			-- the search's ghost was due but every stage is taken: it keeps looking. Rapid Fire
			-- needs no stage (opening it ends the search)
			call("HUD", "SetSearch", "Busy")
			Notify.Show("Neutral", "All stages are busy", "We'll keep looking and call you when one frees up.", {
				Duration = 6,
				Action = "Play Rapid Fire",
				OnAction = function()
					InterfaceController:Open("Rapid")
				end,
			})
		elseif message == "OpenSolo" then
			-- PLAY › Practice put them on a stage: straight to the theme picker
			task.delay(0.35, call, "Queue", "OpenSoloPicker") -- (after the queue card has opened)
		elseif message == "RematchWaiting" then
			call("Queue", "ShowRematch") -- stepped back on: the rival is still on their results
		elseif message == "RivalFinishing" then
			-- stepped onto someone's open practice: they finish their round, then it's a duel
			call("Queue", "RivalFinishing", packet.Opponent, packet.Seconds)
		elseif message == "RivalReady" then
			call("Queue", "RivalReady", packet.Count) -- their round's done: the hand-over countdown
		elseif message == "RestartSoon" then
			-- a server restart is close (Engine/ShutdownService): no new duels, solo still works
			Sounds.Play("Wrong")
			call("HUD", "Toast", "Server restarting soon · no new duels. Practise solo or hop to a new server!")
		elseif message == "PractiseBusy" then
			-- PRACTISE on Binder › Songs while already on a stage
			Sounds.Play("Wrong")
			call("HUD", "Toast", "Step off your stage first, then practise")
		elseif message == "HostPartyFailed" then
			-- HOST A PARTY on the queue card didn't take
			Sounds.Play("Wrong")
			call("HUD", "Toast", if packet.Why == "Full" then "All party stages are busy · try again in a bit" else "You can only host while you're alone on the stage")
		elseif message == "NoStages" then
			-- every stage is taken (Quick Play), or every tutorial lane and stage (the tutorial:
			-- its Welcome comes back so they can try again or skip)
			Sounds.Play("Wrong")
			if packet.Tutorial then
				InterfaceController:Open("Tutorial", "Welcome")
			else
				call("HUD", "Toast", "All stages are busy, try again in a moment")
			end
		end
	end)

	DuelRemote:Connect(function(packet)
		local message = packet.Message
		if message == "PreDuel" then
			DuelController.Info = packet
			-- the tutorial goes straight into its rounds; a Party Stage match shows its pot roll
			-- (no Reel = a custom pool too small to pay out: straight in too)
			if not packet.Tutorial and (not packet.Party or packet.Reel) then
				InterfaceController:Open("PreDuel", packet)
			end
		elseif message == "Votes" then
			call("PreDuel", "UpdateVotes", packet.Votes)
		elseif message == "SoloPool" then
			call("PreDuel", "SetSoloPool", packet.Choice)
		elseif message == "Mode" then
			call("PreDuel", "ShowMode", packet.Mode)
		elseif message == "Start" then
			Sounds.Play("GameStart")
			-- the rounds need silence to hear the snippet: the playlist fades out and pauses
			-- until the duel is over (backToLobby resumes it from the same spot)
			BackgroundMusic.Duck()
			CameraController.Focus(packet.Mode, DuelController.Info)
			InterfaceController:Open("Game", DuelController.Info, packet.Mode)
			call("Game", "SetOpen", packet.Open) -- open practice: the STAGE OPEN chip
		elseif message == "Encore" then
			call("Game", "OnEncore", packet) -- the final round's ENCORE sign
		elseif message == "Winter" then
			call("Game", "OnWinter", packet) -- the event's WINTER ROUND sign
		elseif message == "Round" then
			call("Game", "OnRound", packet)
		elseif message == "RoundGo" then
			call("Game", "OnRoundGo", packet)
		elseif message == "RivalAnswered" then
			call("Game", "OnRivalAnswered", packet.Seconds)
		elseif message == "PlayerAnswered" then
			call("Game", "OnPlayerAnswered", packet.UserId) -- Party Stage FFA ticket
		elseif message == "RoundEnd" then
			call("Game", "OnRoundEnd", packet)
		elseif message == "End" then
			-- a 1v1 with a winner: the victory shot on the winner's stage first (VictoryController
			-- hands the camera back and opens the results itself)
			-- (Party Stage matches get it too, on whoever came first, before their placement card)
			local partyWinner = false
			for _, p in (packet.Party and packet.Party.Placement) or {} do
				partyWinner = partyWinner or (p.Place == 1 and not p.Left)
			end
			-- (beaten by a ghost: no one's stage to show, straight to the results)
			local ghostWon = packet.Ghost and packet.Winner ~= Players.LocalPlayer.UserId
			if (packet.Winner and not (packet.Party or packet.Tutorial or packet.Solo or packet.Draw or ghostWon)) or partyWinner then
				BackgroundMusic.Resume()
				InterfaceController:Open("Victory", packet, DuelController.Info)
				return
			end
			backToLobby()
			if packet.Party then
				call("Party", "ShowResults", packet) -- Party Stage placement + coins
			elseif packet.Tutorial then
				InterfaceController:Open("Tutorial", "Done", packet) -- "You're ready!" instead of results
			else
				InterfaceController:Open("Results", packet, DuelController.Info)
			end
		elseif message == "RematchState" then
			call("Results", "UpdateRematch", packet.Wants)
		-- open practice (Settings › Rivals can join my practice): someone stepped onto your stage
		elseif message == "RivalWaiting" then
			call("Game", "OnRivalWaiting", packet.Name) -- this round is your last
		elseif message == "RivalLeft" then
			call("Game", "OnRivalLeft") -- they stepped off again: practice carries on
		elseif message == "RivalSteppedUp" then
			-- practice is over: the hand-over card counts into the duel (its pre-duel screen
			-- closes this one)
			backToLobby()
			call("SaveStreak", "Hide")
			InterfaceController:Open("RivalUp", packet)
		end
	end)
end

return DuelController
