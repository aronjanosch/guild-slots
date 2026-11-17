-- Load smoke test for the in-game UI, outside the client:
--   luajit tests/smoke_ui.lua
-- Loads every file in TOC order against tests/wowstub.lua, opens the window via the slash
-- command and plays T3 rounds (the solo table) with stops queued into the injected rng (ns.random): a losing
-- round, line wins with take and gamble, quick stop and skipping, a round with free games, a
-- retrigger and an expansion, closing the window mid free games, keyboard and combat handling,
-- refill, the paytable, effects (/gs fx), and random rounds. Runs once per locale (enUS, deDE),
-- and once more with the optional client API switched off in the stub (no CreateLine,
-- SetRotation, SetClipsChildren, SetBlendMode; the bundled fonts fail to load).
--
-- Stops (strips in docs/table-t3-spec.md; these windows do not touch the two stops where T3
-- differs from T2), solo rng order: 5 base stops, then (free games only) the expanding symbol
-- 0..8, then 5 stops per free game.
--   0,0,0,0,0          loses (one book on reel 1)
--   1,16,0,0,0         line 5: 3 x M = 30 at stake 10
--   40,35,52,0,0       three books: lines and scatter 110, ten free games
--   symbol 5           M
--   33,55,50,5,29      free game: three books (retrigger) and M on reels 3, 4, 5 (expansion 300)
--   1,1,1,1,1          free game without a win

local failures = 0

local SOUND_BOOK, SOUND_EXPAND, SOUND_BIG = 875, 31578, 8960
local MEDIA = "Interface\\AddOns\\GuildSlots\\Media\\"
local SOUND_FREE = MEDIA .. "free_start.ogg"
local SOUND_TIER, SOUND_TICK = MEDIA .. "tier_step.ogg", MEDIA .. "count_tick_"
local SOUND_RISER, SOUND_HIT, SOUND_MISS = MEDIA .. "tension_riser.ogg", MEDIA .. "tease_hit.ogg", MEDIA .. "tease_miss.ogg"

local OPTIONAL = { "CreateLine", "SetRotation", "SetClipsChildren", "SetBlendMode" }

local function scenario(locale, lean)
	-- Fresh globals for every run.
	GuildSlotsDB = nil
	local stub = dofile("tests/wowstub.lua")
	stub.locale = locale
	if lean then
		for _, name in ipairs(OPTIONAL) do stub.off[name] = true end
		stub.fontsFail = true
	end

	local values = {}
	local function queue(...)
		for _, v in ipairs({ ... }) do values[#values + 1] = v end
	end
	local function queueFreeRound(extraGames)
		queue(40, 35, 52, 0, 0, 5, 33, 55, 50, 5, 29)
		for _ = 1, extraGames do queue(1, 1, 1, 1, 1) end
	end
	local seed = 12345
	local function random(n)
		local v = table.remove(values, 1)
		if v == nil then
			seed = (seed * 1103515245 + 12345) % 2147483648
			v = seed % n
		end
		assert(v >= 0 and v < n, "queued rng value out of range")
		return v
	end

	-- ns.random must be set before SlotFrame loads; inject through a preloaded ns.
	local ns = { random = random }
	local _, loaded = stub.loadAddon("GuildSlots", "GuildSlots", ns)
	-- TOC and files must not drift apart: every .lua under GuildSlots/ is listed.
	local listed = {}
	for _, path in ipairs(loaded) do listed[path] = true end
	local find = io.popen("find GuildSlots -name '*.lua' | sort")
	for path in find:lines() do
		assert(listed[path], path .. " is not listed in GuildSlots.toc")
	end
	find:close()
	assert(ns.Engine and ns.Ledger and ns.Plan, "Core and Plan loaded from the TOC")

	stub.fire("ADDON_LOADED", "OtherAddon")
	stub.fire("ADDON_LOADED", "GuildSlots")
	assert(type(GuildSlotsDB) == "table", "GuildSlotsDB created")

	local L, Anim, Theme = ns.L, ns.Anim, ns.Theme
	local T3 = ns.Tables.get("T3") -- the solo table
	local W, S = ns.SlotFrame.widgets, ns.SlotFrame.state
	local function fmt(n) return Anim.formatNumber(n, L.THOUSANDS) end

	local function ticks(n, dt)
		for i = 1, n do
			stub.tick(type(dt) == "function" and dt(i) or dt or 1 / 60)
		end
	end
	local function settle()
		local guard = 0
		repeat
			stub.tick(1 / 60)
			guard = guard + 1
			assert(guard < 20000, "animation never settles (phase " .. S.phase .. ")")
		until (S.phase == "idle" or S.phase == "pick") and next(S.counts) == nil
	end
	local function step()
		return S.plan and S.plan.steps[S.si] or nil
	end
	-- Ticks until the current step is of `kind` (and of `game`, if given).
	local function untilStep(kind, game)
		local guard = 0
		while true do
			local s = step()
			if s and s.kind == kind and (game == nil or s.game == game) then
				return s
			end
			assert(S.phase == "round", "round ended before step " .. kind)
			stub.tick(1 / 60)
			guard = guard + 1
			assert(guard < 20000, "step " .. kind .. " never came")
		end
	end
	local function shownMatches(where)
		-- An open take / gamble offer holds the amount at risk back on screen.
		local held = S.game:state() == "gamble" and S.game.pending or 0
		local want = fmt(S.game.balance - held)
		assert(W.balance:GetText() == want,
			where .. ": balance shows " .. tostring(W.balance:GetText()) .. ", game has " .. want)
	end
	local function countSound(id)
		local n = 0
		for _, snd in ipairs(stub.sounds) do
			if snd == id then n = n + 1 end
		end
		return n
	end
	local function onBaseStrips()
		for r = 1, 5 do
			if W.reels[r].strip ~= T3.reels[r] then return false end
		end
		return true
	end

	-- Open via slash command.
	stub.slash("/gs")
	assert(W.frame and W.frame:IsShown(), "window open after /gs")
	assert(W.frame:GetWidth() == 600 and W.frame:GetHeight() == 672, "window 600 x 672")
	assert(W.reelPanel:GetWidth() == 480 and W.reelPanel:GetHeight() == 288, "reel field 480 x 288")
	assert(#W.reels == 5, "five reels")

	-- Every texture and font the theme names is a file under GuildSlots/Media (built by
	-- tools/build_media.py); the stub also checks every add-on path at SetTexture / SetFont.
	local function exists(path)
		local rel = path:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/")
		local fh = io.open(rel)
		if fh then fh:close() end
		return fh ~= nil and rel:find("^GuildSlots/Media/") ~= nil
	end
	local function eachPath(t, fn)
		for _, v in pairs(t) do
			if type(v) == "string" and v:find("^Interface\\AddOns\\") then fn(v)
			elseif type(v) == "table" then eachPath(v, fn) end
		end
	end
	local named = 0
	for _, t in ipairs({ Theme.tex, Theme.icons, Theme.symbols, Theme.symbolsWin, Theme.slices, Theme.fonts }) do
		eachPath(t, function(path)
			named = named + 1
			assert(exists(path), "theme path has no file: " .. path)
		end)
	end
	assert(named > 80, "theme names the art")
	local used = 0
	for path in pairs(stub.files) do
		used = used + 1
		assert(exists(path), "used path has no file: " .. path)
	end
	assert(used > 40, "the window uses the delivered art (" .. used .. " files)")

	-- Optional API: real lines and the bundled fonts, or the fallbacks.
	local titleFont = W.title:GetFont()
	if lean then
		assert(W.realLines == false, "staircase lines without CreateLine")
		assert(W.lineSegs[1][1]:GetObjectType() == "Texture", "segments are textures")
		assert(titleFont == "Fonts\\MORPHEUS.TTF", "title falls back to the game font: " .. tostring(titleFont))
		assert(W.balance:GetFont() == "Fonts\\ARIALN.TTF", "numbers fall back to Arial Narrow")
	else
		assert(W.realLines == true, "lines drawn with CreateLine")
		assert(W.lineSegs[1][1]:GetObjectType() == "Line", "line objects")
		assert(titleFont:find("CinzelDecorative%-Black"), "title in Cinzel Decorative")
		assert(W.win:GetFont():find("Marcellus"), "message line in Marcellus")
		assert(W.balance:GetFont():find("ArchivoNarrow%-Bold"), "numbers in Archivo Narrow")
	end
	-- Markers: left at the row a line starts in, right at the row it ends in.
	local function markerY(m) local _, _, _, _, y = m.normal:GetPoint(1) return -y end
	assert(markerY(W.markers[2][1]) == 166 and markerY(W.markers[10][1]) == 238, "left row 0: lines 2 .. 10")
	assert(markerY(W.markers[8][1]) == 426 and markerY(W.markers[8][2]) == 214, "line 8 starts bottom, ends top")
	local found = false
	for _, n in ipairs(UISpecialFrames) do found = found or n == "GuildSlotsFrame" end
	assert(found, "registered for Escape")
	assert(W.frame:IsKeyboardEnabled(), "keyboard enabled out of combat")
	assert(S.game.tbl.id == "T3", "solo plays T3")
	shownMatches("open")

	-- 1. Losing round.
	queue(0, 0, 0, 0, 0)
	local books = countSound(SOUND_BOOK)
	W.spin:Click()
	assert(S.phase == "round", "round running")
	assert(W.spin.label:GetText() == L.STOP, "button reads STOP while the reels turn")
	ticks(30)
	assert(step().kind == "spin", "still spinning after 0.5 s")
	assert(stub.isPlaying("reel_spin"), "reel sound runs while spinning")
	assert(W.balance:GetText() == fmt(990), "stake taken at once")
	settle()
	assert(not stub.isPlaying("reel_spin"), "reel sound stopped after the last reel")
	assert(countSound("Interface\\AddOns\\GuildSlots\\Media\\reel_stop.ogg") == 5, "one stop sound per reel")
	assert(countSound(SOUND_BOOK) == books + 1, "book landing sound for reel 1")
	assert(S.game.balance == 990, "990 after a loss")
	assert(not W.offerRow:IsShown(), "no offer after a loss")
	shownMatches("after loss")
	for r = 1, 5 do
		assert(math.floor(W.reels[r].x + 0.5) == 0, "reel " .. r .. " on its stop")
	end

	-- 2. Line win shown line by line, then take.
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	local all = untilStep("allLines")
	assert(#all.lines == 1, "one winning line")
	assert(W.lineSegs[5][1]:IsShown(), "line 5 drawn while all lines flash")
	untilStep("line")
	assert(W.win:GetText() == string.format(L.LINE_WIN, 5, 3, L.SYM_M, fmt(30)), "line text: " .. tostring(W.win:GetText()))
	assert(W.markers[5].lit and not W.markers[1].lit, "marker of line 5 lit")
	assert(W.cells[1][3].glow:IsShown(), "line 5 starts bottom left")
	assert(W.cells[3][1].glow:IsShown(), "and reaches the top of reel 3")
	assert(W.cells[1][3].win:IsShown() and W.cells[1][3].win:GetTexture() == Theme.symbolsWin.M, "winning art")
	assert(not W.cells[4][2].glow:IsShown() and not W.cells[4][2].win:IsShown(), "reel 4 is not part of the win")
	assert(W.cells[1][1].dim:IsShown(), "other cells dimmed")
	ticks(2)
	local sparkling = 0
	for _, sp in ipairs(W.sparkles.list) do if sp.tex:IsShown() then sparkling = sparkling + 1 end end
	assert(sparkling >= 1, "sparkles on the winning cells")
	settle()
	assert(S.game.balance == 1010, "990 - 10 + 30")
	assert(W.winAmount:GetText() == fmt(30), "win shows 30")
	assert(W.offerRow:IsShown(), "take/gamble offered")
	assert(W.cells[1][3].glow:IsShown(), "winning cells stay marked")
	assert(W.win:GetText() == string.format(L.OFFER_HINT, fmt(30)), "offer hint")
	shownMatches("after line win")
	W.take:Click()
	assert(not W.offerRow:IsShown(), "offer closed after take")
	assert(S.game:state() == "idle", "idle after take")

	-- 3. Gamble as a card: GAMBLE shows the card face down, the pick draws (rng 0 wins, 1
	-- loses); a won step shows the picked colour, a lost one the other colour.
	local function flipped()
		ticks(math.ceil(Theme.timing.gambleFlip * 60) + 2)
		return W.card:GetTexture()
	end
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	settle()
	W.gamble:Click()
	assert(S.phase == "pick" and W.cardOverlay:IsShown(), "card shown")
	assert(W.card:GetTexture() == Theme.tex.cardBack, "face down")
	assert(W.red:IsShown() and W.black:IsShown(), "red and black offered")
	assert(W.gambleLine:GetText():find(fmt(60), 1, true), "amount at stake and the double shown")
	assert(W.take:IsShown() and W.take.enabled and not W.gamble:IsShown(), "take stays available")
	assert(not W.spin.enabled, "no spin while the card waits")
	assert(S.game.balance == 1030, "nothing drawn before the pick")
	queue(0)
	W.red:Click()
	assert(S.phase == "flip", "card turns")
	assert(flipped() == Theme.tex.cardRed, "won: the picked colour")
	assert(W.lastCards[1]:IsShown() and W.lastCards[1]:GetTexture() == Theme.tex.cardRed, "last cards")
	settle()
	assert(S.phase == "pick" and W.cardOverlay:IsShown(), "after a won step the card stays for the next pick")
	assert(W.card:GetTexture() == Theme.tex.cardBack and W.red:IsShown() and W.black:IsShown(), "face down again")
	assert(W.gambleLine:GetText():find(fmt(120), 1, true), "the doubled amount is now at stake")
	assert(S.game.balance == 1030 + 30, "won gamble adds 30")
	assert(W.winAmount:GetText() == fmt(60), "last win shows the doubled amount")
	assert(W.take.label:GetText():find(fmt(60), 1, true), "take shows 60")
	shownMatches("after gamble win")
	queue(1)
	W.red:Click()
	assert(flipped() == Theme.tex.cardBlack, "lost: the other colour")
	settle()
	assert(S.game.balance == 1060 - 60, "lost gamble")
	assert(W.winAmount:GetText() == "–", "last win cleared by the lost gamble")
	assert(not W.offerRow:IsShown(), "no offer after a loss")
	shownMatches("after gamble loss")
	-- Black, won; then take while the card waits.
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	settle()
	W.gamble:Click()
	queue(0)
	W.black:Click()
	assert(flipped() == Theme.tex.cardBlack, "won with black: black")
	settle()
	W.gamble:Click()
	W.take:Click()
	assert(S.phase == "idle" and not W.cardOverlay:IsShown() and S.game:state() == "idle", "take from the card")
	assert(S.game.balance == 1000 - 10 + 30 + 30, "took 60")
	assert(W.balance:GetText() == fmt(990), "the amount at risk was held back until the take")
	settle()
	shownMatches("after take from the card")

	-- 4. Quick stop, then skipping the presentation, uneven frame times.
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	ticks(12)
	W.spin:Click() -- quick stop
	assert(W.spin.label:GetText() == L.SKIP, "button reads SKIP after the quick stop")
	ticks(30, function(i) return (i % 3 == 0) and 0.1 or 0.004 end)
	assert(step() == nil or step().kind ~= "spin", "quick stop landed within 0.5 s")
	untilStep("line")
	W.spin:Click() -- skip
	assert(S.phase == "idle", "skipped to the end state")
	assert(W.winAmount:GetText() == fmt(30), "total at its end value")
	assert(W.offerRow:IsShown(), "offer after skipping")
	settle()
	shownMatches("after skip")
	-- A spin during the offer takes the win; a second click while the reels turn stops them,
	-- a third skips everything.
	queue(0, 0, 0, 0, 0)
	W.spin:Click()
	assert(S.game:state() == "idle" and S.game.balance == 1050 + 30 - 10 - 10, "offer taken by the next spin")
	W.spin:Click()
	W.spin:Click()
	assert(S.phase == "idle", "skip during the spin ends the round")
	for r = 1, 5 do
		assert(math.floor(W.reels[r].x + 0.5) == 0, "reel " .. r .. " on its stop after skip")
	end
	settle()
	shownMatches("after take by spin")

	-- 5. Free games with anticipation, intro, retrigger, expansion, skipping, big win.
	local before = S.game.balance
	local freeSounds, expandSounds, bigSounds = countSound(SOUND_FREE), countSound(SOUND_EXPAND), countSound(SOUND_BIG)
	queueFreeRound(19)
	W.spin:Click()
	local spin0 = step()
	assert(spin0.tease == 3, "two books on reels 1 and 2 tease reel 3")
	local guard = 0
	while W.reels[2]:isSpinning() or not W.reels[3]:isSpinning() do
		stub.tick(1 / 60)
		guard = guard + 1
		assert(guard < 600, "reel 2 never landed before reel 3")
	end
	stub.tick(1 / 60)
	assert(W.tease[3]:IsShown() and W.tease[5]:IsShown(), "anticipation glow on the remaining reels")
	assert(not W.tease[1]:IsShown(), "no glow on a landed reel")
	untilStep("scatter")
	assert(W.cells[1][2].glow:IsShown() and W.cells[3][2].glow:IsShown(), "books highlighted")
	assert(W.cells[1][2].win:GetTexture() == Theme.symbolsWin.B, "tome art")
	assert(W.win:GetText() == string.format(L.SCATTER_WIN, 3, L.SYM_B, fmt(20)), "scatter text")
	untilStep("intro")
	assert(W.win:GetText() == string.format(L.FREE_TRIGGER, 3, 10), "tomes hint")
	ticks(math.ceil(Theme.timing.introPulse * 60) + 2)
	assert(W.banner:IsShown() and W.bannerTitle:GetText() == string.format(L.FREE_GAMES, 10), "intro banner")
	ticks(math.ceil((Theme.timing.introShuffleAt - Theme.timing.introPulse) * 60) + 2)
	assert(W.bannerIcon:IsShown(), "expanding symbol shuffles")
	assert(W.book:IsShown(), "the tome opens")
	assert(W.banner:IsShown() and W.bannerArt:GetTexture() == Theme.tex.bannerFree, "free-games banner")
	untilStep("spin", 1)
	assert(S.free and W.freeBar:IsShown(), "free-game mode")
	assert(W.reels[1].strip == T3.freeReels[1], "free strips")
	assert(W.freeCounter:GetText() == string.format(L.FREE_COUNTER, 1, 10), "counter 1 / 10")
	assert(W.badge:GetTexture() == Theme.symbols.M, "badge shows the expanding symbol")
	assert(W.expName:GetText() == L.SYM_M, "expanding symbol named")
	assert(W.bgTiles.tex[1]:GetTexture() == Theme.tex.bgFree and W.reelBg:GetTexture() == Theme.tex.reelBgFree,
		"free-game look")
	assert(W.footBalance:IsShown() and not W.refill:IsShown(), "balance under the buttons in free games")
	assert(W.win:GetText() == string.format(L.FREE_HINT, 1, 10, fmt(10)), "free-game hint")
	assert(W.bannerSub:GetText() == "" and not W.banner:IsShown(), "intro banner gone")
	assert(countSound(SOUND_FREE) == freeSounds + 1, "free-game start sound")
	untilStep("retrigger", 1)
	assert(W.bannerTitle:GetText() == string.format(L.FREE_MORE, 10), "+10 banner")
	assert(W.freeCounter:GetText() == string.format(L.FREE_COUNTER, 1, 20), "counter grows to 20")
	untilStep("expand", 1)
	ticks(10)
	assert(W.expand[3].bg:IsShown() and W.expand[3].bg:GetTexture() == Theme.tex.expandColumn, "reel 3 expands first")
	untilStep("expandWin", 1)
	assert(W.expand[3].bg:IsShown() and W.expand[5].bg:IsShown(), "expanded reels stay")
	assert(W.expand[5].icons[1]:GetAlpha() == 1, "expansion fills the reel")
	assert(countSound(SOUND_EXPAND) >= expandSounds + 3, "expansion sound per reel")
	assert(W.markers[1].lit and W.markers[10].lit, "expansion pays on all lines")
	untilStep("spin", 2)
	assert(not W.expand[3].bg:IsShown(), "expansion cleared for the next game")
	assert(W.freeTotal:GetText() == fmt(1075), "free total after game 1")
	W.spin:Click() -- skip game 2
	assert(step().game == 3 and step().kind == "spin", "skip jumps to the next free game")
	assert(W.freeCounter:GetText() == string.format(L.FREE_COUNTER, 3, 20), "counter 3 / 20")
	for _ = 3, 19 do W.spin:Click() end
	assert(step().game == 20, "at the last free game")
	untilStep("summary")
	assert(W.bannerTitle:GetText() == L.FREE_OVER, "summary banner")
	assert(onBaseStrips() and not S.free and not W.freeBar:IsShown(), "back to the base reels")
	assert(W.bgTiles.tex[1]:GetTexture() == Theme.tex.bg, "wood again")
	local px = { W.frame:GetPoint(1) }
	local tierSounds, tickSounds = countSound(SOUND_TIER), 0
	for i = 1, 8 do tickSounds = tickSounds + countSound(SOUND_TICK .. i .. ".ogg") end
	local big = untilStep("big")
	assert(big.level == 3, "118x is legendary")
	ticks(5)
	assert(W.bannerTitle:GetText() == L.BIG_WIN_1, "the banner starts at BIG WIN")
	assert(W.bannerArt:GetTexture() == Theme.tex.bannerBig, "big win banner art")
	assert(W.rain.coins[1]:IsShown() and W.rays.tex:IsShown(), "coin rain and rays")
	assert(W.rain.count == Theme.layout.coinsTier[1], "first tier: fewer coins")
	assert(W.bannerPop.frame:GetScale() < 1.12 + 1e-9, "banner pops")
	local raysCoord = W.rays.tex._coord[1]
	ticks(30)
	assert(W.rays.tex._coord[1] ~= raysCoord, "rays turn")
	-- Tier steps: HUGE, then LEGENDARY, each with a shake that moves the window and puts it back.
	local shook, titles = false, { [L.BIG_WIN_1] = true }
	guard = 0
	while step() == big do
		stub.tick(1 / 60)
		titles[W.bannerTitle:GetText()] = true
		local _, _, _, x, y = W.frame:GetPoint(1)
		if x ~= px[4] or y ~= px[5] then shook = true end
		assert(W.frame:GetNumPoints() == 1, "one anchor while shaking")
		guard = guard + 1
		assert(guard < 2000, "big win never ends")
		if S.bigTier == 3 and not titles.checked then
			titles.checked = true
			assert(W.rain.count == Theme.layout.coinsTier[3], "more coins at the top tier")
			local onScreen = 0
			for _, coin in ipairs(W.rain.coins) do if coin:IsShown() then onScreen = onScreen + 1 end end
			assert(onScreen > 5 and #W.rain.coins <= 30, "coins fall, at most 30")
		end
	end
	assert(titles[L.BIG_WIN_2] and titles[L.BIG_WIN_3], "the banner stepped up through HUGE to LEGENDARY")
	assert(shook, "the window shook at a tier step")
	local qx = { W.frame:GetPoint(1) }
	for i = 1, 5 do assert(qx[i] == px[i], "window position restored exactly (" .. i .. ")") end
	assert(countSound(SOUND_TIER) == tierSounds + 2, "one tier sound per step up")
	local ladder, lastTick = 0, 0
	for _, snd in ipairs(stub.sounds) do
		local n = type(snd) == "string" and tonumber(snd:match("count_tick_(%d)%.ogg$"))
		if n then
			ladder = ladder + 1
			lastTick = n
		end
	end
	assert(ladder - tickSounds >= 10 and lastTick == 8, "a rising ladder of count ticks")
	assert(countSound(SOUND_BIG) == bigSounds + 1, "big win sound")
	settle()
	assert(not W.rain.coins[1]:IsShown() and not W.rays.tex:IsShown(), "celebration over")
	assert(S.game.balance == before - 10 + 1185, "free-game round paid")
	assert(W.winAmount:GetText() == fmt(1185), "total 1185")
	for r = 1, 5 do
		assert(math.floor(W.reels[r].x + 0.5) == S.result.round.stops[r], "base window shown again")
	end
	assert(W.offerRow:IsShown(), "offer after free games")
	shownMatches("after free games")
	W.take:Click()

	-- 6. Closing the window mid free games settles the whole round.
	before = S.game.balance
	queueFreeRound(19)
	W.spin:Click()
	untilStep("spin", 2)
	local soundCount = #stub.sounds
	stub.slash("/gslots")
	assert(not W.frame:IsShown(), "closed")
	assert(#stub.sounds == soundCount, "settling plays no sounds")
	assert(S.phase == "idle", "settled on close")
	assert(not S.free and onBaseStrips(), "base reels after settling")
	assert(not W.banner:IsShown(), "no banner left")
	for _, coin in ipairs(W.rain.coins) do assert(not coin:IsShown(), "no coin left after closing") end
	assert(not W.spinGlow:IsShown(), "no glow left after closing")
	assert(S.game.balance == before - 10 + 1185, "balance after settling")
	shownMatches("after close")
	assert(W.winAmount:GetText() == fmt(1185), "settled total")
	stub.slash("/gs")
	W.take:Click()

	-- 7. Space key: only with the mouse over the window; other keys propagate.
	local onKey = W.frame:GetScript("OnKeyDown")
	stub.mouseOver = false
	queue(0, 0, 0, 0, 0)
	onKey(W.frame, "SPACE")
	assert(S.phase == "idle", "space ignored without the mouse over the window")
	local upd = W.frame:GetScript("OnUpdate")
	for _ = 1, 20 do upd(W.frame, 0.1) end
	assert(math.abs(W.frame:GetAlpha() - 0.5) < 1e-9, "window fades to half while the mouse is elsewhere")
	stub.mouseOver = true
	for _ = 1, 20 do upd(W.frame, 0.1) end
	assert(W.frame:GetAlpha() == 1, "window is opaque while hovered")
	onKey(W.frame, "W")
	assert(W.frame._propagate == true, "other keys propagate")
	onKey(W.frame, "SPACE")
	assert(S.phase == "round", "space spins")
	assert(W.frame._propagate == false, "space consumed")
	onKey(W.frame, "SPACE") -- quick stop
	onKey(W.frame, "SPACE") -- skip
	assert(S.phase == "idle", "space skips")
	settle()
	shownMatches("after space spin")

	-- 8. Combat: keyboard released, space does nothing.
	stub.fire("PLAYER_REGEN_DISABLED")
	stub.combat = true
	assert(not W.frame:IsKeyboardEnabled(), "keyboard released in combat")
	onKey(W.frame, "SPACE")
	assert(S.phase == "idle", "no spin from keys in combat")
	W.spin:Click() -- mouse still works
	settle()
	stub.combat = false
	stub.fire("PLAYER_REGEN_ENABLED")
	assert(W.frame:IsKeyboardEnabled(), "keyboard back after combat")
	if W.offerRow:IsShown() then W.take:Click() end

	-- 9. No funds, refill.
	S.game.balance = 5
	W.spin:Click()
	assert(S.phase == "idle", "no spin without funds")
	assert(W.win:GetText() == L.NO_FUNDS, "no funds message")
	W.refill:Click()
	assert(S.game.balance == 1000, "refilled")
	shownMatches("after refill")

	-- 10. Paytable overlay with pays at the current stake.
	local h = W.frame:GetHeight()
	W.payToggle:Click()
	assert(W.paytable:IsShown() and W.frame:GetHeight() == h, "paytable opens over the reels")
	assert(W.ptContent:IsShown() and not W.ptUnsupported:IsShown(), "lines paytable")
	assert(W.ptRows.M[2]:GetText() == "5" and W.ptRows.M[5]:GetText() == "750", "M pays at stake 10")
	assert(W.ptRows.K[2]:GetText() == "–", "K pays nothing for two")
	assert(W.ptRows.B[3]:GetText() == "20" and W.ptRows.B[2]:GetText() == "–", "tome pays times the stake")
	assert(W.ptRtp:GetText() == string.format(L.RTP, 91.99560947007686), "return rate of T3")
	W.pills[3]:Click()
	assert(S.game.stake == 100, "stake 100")
	assert(W.pills[3].selected and not W.pills[1].selected, "pill selected")
	assert(W.ptRows.L[5]:GetText() == fmt(50000), "L pays at stake 100")
	assert(W.ptRows.B[5]:GetText() == fmt(20000), "five tomes at stake 100")
	assert(W.ptBook:GetText():find(fmt(100), 1, true), "note names the stake")
	assert(W.stakeValue:GetText() == fmt(100) and W.stakeSub:GetText() == string.format(L.STAKE_SUB, 10, fmt(10)),
		"stake display")
	W.payToggle:Click()
	assert(not W.paytable:IsShown(), "paytable closes")
	W.payToggle:Click()
	queue(0, 0, 0, 0, 0)
	W.spin:Click()
	assert(not W.paytable:IsShown(), "a spin closes the paytable")
	settle()
	W.pills[1]:Click()

	-- 11. Sound toggle, slash options, saved state.
	local played = #stub.sounds
	assert(played > 0, "sounds played")
	W.sound:Click()
	assert(GuildSlotsDB.sound == false, "sound off saved")
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	settle()
	assert(#stub.sounds == played, "no sounds when off")
	W.take:Click()
	stub.slash("/gs", "sound")
	assert(GuildSlotsDB.sound == true, "sound on via slash")
	stub.slash("/gs", "space")
	assert(GuildSlotsDB.space == false and not W.frame:IsKeyboardEnabled(), "space option off")
	stub.slash("/gs", "space")
	stub.slash("/gs", "help")
	W.frame:GetScript("OnDragStop")(W.frame)
	assert(type(GuildSlotsDB.pos) == "table", "position saved")
	stub.slash("/gs", "reset")
	assert(GuildSlotsDB.pos == nil, "position reset")
	assert(GuildSlotsDB.soloBalance == S.game.balance, "balance saved")
	assert(W.footer:GetText() == L.FOOTER, "footer text")

	-- 11b. Effects: the gold button breathes while idle; /gs fx keeps only lines, pulses and
	-- count-ups.
	if W.offerRow:IsShown() then W.take:Click() end
	ticks(2)
	assert(W.spinGlow:IsShown(), "spin button breathes while idle")
	stub.slash("/gs", "fx")
	assert(GuildSlotsDB.fx == false, "fewer effects saved")
	ticks(2)
	assert(not W.spinGlow:IsShown(), "no breathing with fewer effects")
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	untilStep("line")
	ticks(3)
	for _, sp in ipairs(W.sparkles.list) do assert(not sp.tex:IsShown(), "no sparkles with fewer effects") end
	assert(W.lineSegs[5][1]:IsShown(), "lines still drawn")
	settle()
	if W.offerRow:IsShown() then W.take:Click() end
	queueFreeRound(19)
	W.spin:Click()
	local lowPoint = { W.frame:GetPoint(1) }
	local soft, ladderBefore = countSound(MEDIA .. "count_tick_soft.ogg"), 0
	for i = 1, 8 do ladderBefore = ladderBefore + countSound(SOUND_TICK .. i .. ".ogg") end
	local tiersBefore = countSound(SOUND_TIER)
	untilStep("big")
	ticks(5)
	assert(W.banner:IsShown() and W.bannerAmount:GetText() ~= "", "banner and count-up still shown")
	assert(not W.rain.coins[1]:IsShown() and not W.rays.tex:IsShown(), "no coin rain, no rays")
	assert(W.bannerPop.frame:GetScale() == 1, "no pop")
	while step() and step().kind == "big" do
		stub.tick(1 / 60)
		local _, _, _, x, y = W.frame:GetPoint(1)
		assert(x == lowPoint[4] and y == lowPoint[5], "no shake with fewer effects")
	end
	assert(countSound(MEDIA .. "count_tick_soft.ogg") == soft + 1, "one quiet tick instead of the ladder")
	local ladderAfter = 0
	for i = 1, 8 do ladderAfter = ladderAfter + countSound(SOUND_TICK .. i .. ".ogg") end
	assert(ladderAfter == ladderBefore, "no tick ladder with fewer effects")
	assert(countSound(SOUND_TIER) == tiersBefore + 2, "the banner still steps up")
	assert(W.bannerTitle:GetText() == L.BIG_WIN_3 or not W.banner:IsShown(), "and reaches LEGENDARY")
	settle()
	if W.offerRow:IsShown() then W.take:Click() end
	stub.slash("/gs", "fx")
	assert(GuildSlotsDB.fx == true, "all effects again")

	-- 11c. Every sound the theme names as a file exists on disk.
	local files = 0
	for key, snd in pairs(Theme.sounds) do
		if type(snd) == "string" and snd:find("%.ogg$") then
			files = files + 1
			local fh = io.open("GuildSlots/" .. snd:gsub("\\", "/"))
			assert(fh, "sound file missing for " .. key .. ": " .. snd)
			fh:close()
		end
	end
	assert(files >= 16, "the theme names the generated sounds")

	-- 11d. Anticipation: two tomes, the riser runs while the teased reels turn; a third tome
	-- brings the hit sting, none the miss thud. The teased reels brake longer.
	local function riserRuns() return stub.isPlaying("tension_riser") end
	queue(40, 35, 0, 0, 0)
	local misses, hits = countSound(SOUND_MISS), countSound(SOUND_HIT)
	W.spin:Click()
	local sp = step()
	assert(sp.tease == 3 and sp.teaseKind == "books" and sp.teaseHit == false, "two tomes, no third")
	assert(sp.decel[3] > Theme.timing.decel, "teased reels brake longer")
	assert(W.reels[3].plan.h == sp.decel[3], "the reel got the longer braking")
	local heard = false
	guard = 0
	while step() == sp do
		stub.tick(1 / 60)
		heard = heard or riserRuns()
		guard = guard + 1
		assert(guard < 1000, "teased spin never ends")
	end
	assert(heard, "tension riser while the teased reels turn")
	assert(not riserRuns(), "riser stopped when the last reel landed")
	assert(countSound(SOUND_MISS) == misses + 1 and countSound(SOUND_HIT) == hits, "miss thud")
	settle()
	if W.offerRow:IsShown() then W.take:Click() end
	queueFreeRound(19)
	W.spin:Click()
	untilStep("allLines")
	assert(not riserRuns(), "riser stopped")
	assert(countSound(SOUND_HIT) == hits + 1, "hit sting on the third tome")
	settle()
	if W.offerRow:IsShown() then W.take:Click() end

	-- 11e. Turbo: the same round in clearly less time, the same end state.
	local function timed(fn)
		local t0 = GetTime()
		fn()
		settle()
		return GetTime() - t0
	end
	local b0 = S.game.balance
	queueFreeRound(19)
	local normal = timed(function() W.spin:Click() end)
	local normalBalance, normalShown = S.game.balance - b0, W.winAmount:GetText()
	if W.offerRow:IsShown() then W.take:Click() end
	W.turbo:Click()
	assert(GuildSlotsDB.turbo == true and W.turbo.selected, "turbo saved and shown")
	b0 = S.game.balance
	queueFreeRound(19)
	local turbo = timed(function() W.spin:Click() end)
	assert(turbo < normal * 0.6, "turbo is clearly faster: " .. turbo .. " s vs " .. normal .. " s")
	assert(S.game.balance - b0 == normalBalance and W.winAmount:GetText() == normalShown, "same end state")
	assert(W.offerRow:IsShown(), "offer after a turbo round")
	shownMatches("after turbo")
	W.take:Click()
	stub.slash("/gs", "turbo")
	assert(GuildSlotsDB.turbo == false and not W.turbo.selected, "/gs turbo toggles it off")

	-- 11f. Session panel after a known sequence of rounds.
	W.sessionBtn:Click()
	assert(W.sessionPanel:IsShown(), "session panel open")
	W.sessionReset:Click()
	assert(W.sessionRows.rounds:GetText() == "0", "reset")
	queue(0, 0, 0, 0, 0)
	W.spin:Click()
	settle()
	queue(1, 16, 0, 0, 0)
	W.spin:Click()
	settle()
	W.take:Click()
	queueFreeRound(19)
	W.spin:Click()
	settle()
	W.take:Click()
	local R = W.sessionRows
	assert(R.rounds:GetText() == "3", "3 rounds")
	assert(R.staked:GetText() == fmt(30), "30 staked")
	assert(R.won:GetText() == fmt(1215), "won 30 + 1185")
	assert(R.net:GetText() == "+" .. fmt(1185), "net")
	assert(R.best:GetText():find(fmt(1185), 1, true) and R.best:GetText():find("118.5", 1, true), "best win with multiplier")
	assert(R.streak:GetText() == string.format(L.STREAK_WIN, 2), "two won in a row")
	assert(R.series:GetText() == "1", "one series")
	W.sessionBtn:Click()
	assert(not W.sessionPanel:IsShown(), "session panel closed")

	-- 11g. Autoplay: an on/off toggle. Rounds start by themselves; an open take / gamble offer
	-- pauses it until the player decides; it never gambles on its own.
	if W.offerRow:IsShown() then W.take:Click() end
	settle()
	local spins, realSpin = 0, S.game.spin
	S.game.spin = function(...)
		spins = spins + 1
		return realSpin(...)
	end
	local gambles, realGamble = 0, S.game.gamble
	S.game.gamble = function(...)
		gambles = gambles + 1
		return realGamble(...)
	end
	local function untilPaused()
		guard = 0
		repeat
			stub.tick(1 / 60)
			guard = guard + 1
			assert(guard < 20000, "autoplay never pauses")
		until S.phase == "idle" and S.offer and next(S.counts) == nil
	end
	local function untilRound()
		guard = 0
		while S.phase ~= "round" do
			stub.tick(1 / 60)
			guard = guard + 1
			assert(guard < 600, "autoplay did not go on")
		end
	end
	local function quiet(sec)
		local n = spins
		ticks(math.ceil(sec * 60))
		return spins == n
	end
	-- On while idle: the first round at once; losses roll on, the line win pauses it.
	queue(0, 0, 0, 0, 0)
	queue(0, 0, 0, 0, 0)
	queue(1, 16, 0, 0, 0)
	W.auto:Click()
	assert(S.auto and W.auto.selected, "auto on, the toggle selected")
	assert(S.phase == "round", "first round at once")
	assert(spins == 1, "one spin")
	assert(W.spin.label:GetText() == L.STOP, "the spin button keeps its label")
	untilPaused()
	assert(spins == 3, "two losses, then the win: " .. spins)
	assert(S.auto and W.auto.selected and W.offerRow:IsShown(), "paused on the offer, auto still on")
	assert(W.win:GetText() == string.format(L.AUTO_OFFER_HINT, fmt(30)), "paused hint")
	assert(quiet(3), "no round while the offer waits")
	-- TAKE: collected, autoplay goes on.
	b0 = S.game.balance
	queue(1, 16, 0, 0, 0)
	W.take:Click()
	assert(S.game.balance == b0 and S.game:state() == "idle", "collected")
	untilRound()
	untilPaused()
	-- GAMBLE, lost: goes on after the card.
	W.gamble:Click()
	queue(1)
	W.red:Click()
	queue(1, 16, 0, 0, 0)
	untilRound()
	assert(S.game.balance == b0 - 10 + 30 - 30 - 10 + 30, "lost gamble booked, next round booked: " .. S.game.balance)
	untilPaused()
	-- GAMBLE, won, then taken from the card: goes on.
	W.gamble:Click()
	queue(0)
	W.red:Click()
	guard = 0
	while S.phase ~= "pick" do
		stub.tick(1 / 60)
		guard = guard + 1
		assert(guard < 600, "card never back")
	end
	assert(quiet(2) and S.phase == "pick", "no round while the card waits")
	W.take:Click()
	queue(1, 16, 0, 0, 0)
	untilRound()
	untilPaused()
	-- The spin button with the offer open collects and spins; a second click quick-stops and
	-- leaves autoplay on; free games play through and the series win pauses it.
	local n = spins
	queue(0, 0, 0, 0, 0)
	queue(0, 0, 0, 0, 0)
	queueFreeRound(19)
	W.spin:Click()
	assert(spins == n + 1 and S.phase == "round" and S.game:state() == "idle", "collected and spun")
	W.spin:Click()
	assert(S.auto and S.quick, "quick stop, autoplay stays on")
	untilPaused()
	assert(spins == n + 3 and S.result.round.free, "free games played through, then the series win pauses")
	assert(gambles == 2, "only the player's two gambles")
	-- Off during a round: the round goes on, nothing after it.
	queue(0, 0, 0, 0, 0)
	W.take:Click()
	untilRound()
	W.auto:Click()
	assert(not S.auto and not W.auto.selected and S.phase == "round", "off; the round goes on")
	settle()
	assert(quiet(3), "no further round")
	shownMatches("after autoplay off")
	-- On during a round: goes on after it.
	queue(0, 0, 0, 0, 0)
	queue(0, 0, 0, 0, 0)
	W.spin:Click()
	W.auto:Click()
	n = spins
	untilRound() -- still the manual one
	guard = 0
	while spins == n do
		stub.tick(1 / 60)
		guard = guard + 1
		assert(guard < 1200, "autoplay did not take over after the running round")
	end
	W.auto:Click()
	settle()
	if W.offerRow:IsShown() then W.take:Click() end
	-- No funds: off with the line.
	settle()
	S.game.balance = 25
	queue(0, 0, 0, 0, 0)
	queue(0, 0, 0, 0, 0)
	W.auto:Click()
	guard = 0
	while S.auto do
		stub.tick(1 / 60)
		guard = guard + 1
		assert(guard < 20000, "autoplay never ends without funds")
	end
	settle()
	assert(S.game.balance == 5, "two rounds, then no funds")
	assert(W.win:GetText() == string.format(L.AUTO_END_CODE, L.NO_FUNDS), "no-funds line")
	W.refill:Click()
	-- Combat: off, and it does not switch on in combat.
	W.auto:Click()
	ticks(3)
	stub.fire("PLAYER_REGEN_DISABLED")
	stub.combat = true
	assert(not S.auto, "combat switches it off")
	W.auto:Click()
	assert(not S.auto, "not on in combat")
	settle()
	stub.combat = false
	stub.fire("PLAYER_REGEN_ENABLED")
	if W.offerRow:IsShown() then W.take:Click() end
	settle()
	-- Closing the window mid-round: the round is finished and booked, then autoplay is off.
	queue(1, 16, 0, 0, 0)
	W.auto:Click()
	assert(S.phase == "round" and step().kind == "spin", "a round runs")
	local booked = S.game.balance
	stub.slash("/gs")
	assert(not W.frame:IsShown() and not S.auto and S.phase == "idle", "closed: settled, auto off")
	assert(S.game.balance == booked and GuildSlotsDB.soloBalance == booked, "the round is booked and saved")
	assert(S.game:state() == "gamble" and S.game.pending == 30, "its win is on offer")
	assert(W.winAmount:GetText() == fmt(30), "the finished round is shown")
	shownMatches("after closing mid-round")
	n = spins
	ticks(120)
	stub.slash("/gs")
	ticks(180)
	assert(spins == n and not S.auto and not W.auto.selected, "no further spin after reopening")
	W.take:Click()
	-- /gs auto toggles it.
	stub.slash("/gs", "auto")
	assert(S.auto and W.auto.selected, "/gs auto on")
	stub.slash("/gs", "auto")
	assert(not S.auto, "/gs auto off")
	settle()
	if W.offerRow:IsShown() then W.take:Click() end
	S.game.spin, S.game.gamble = nil, nil -- back to the methods
	shownMatches("after autoplay")

	-- 11h. Bonus buy (solo): pays 64 x the stake, plays ten free games from the intro on.
	assert(W.buy:IsShown() and W.buy.label:GetText():find(fmt(640), 1, true), "buy button with the price")
	b0 = S.game.balance
	queue(5, 33, 55, 50, 5, 29)
	for _ = 1, 19 do queue(1, 1, 1, 1, 1) end
	local freeBefore = countSound(SOUND_FREE)
	W.buy:Click()
	assert(S.phase == "round" and step().kind == "intro" and step().bought, "starts with the intro")
	assert(W.balance:GetText() == fmt(b0 - 640), "price taken at once")
	assert(W.win:GetText() == string.format(L.FREE_BOUGHT, 10), "bought line")
	assert(countSound(SOUND_FREE) == freeBefore + 1, "free-games sting")
	ticks(10)
	assert(W.banner:IsShown() and W.bannerTitle:GetText() == string.format(L.FREE_GAMES, 10), "intro banner")
	untilStep("spin", 1)
	assert(S.free and W.reels[1].strip == T3.freeReels[1], "free games")
	assert(not W.buy:IsShown(), "no buy button during the series")
	untilStep("summary")
	settle()
	assert(S.game.balance == b0 - 640 + 1075, "balance minus the price plus the series win")
	assert(W.offerRow:IsShown() and S.game.pending == 1075, "take / gamble on the series win")
	assert(onBaseStrips(), "back on the base reels")
	shownMatches("after the bought series")
	W.take:Click()
	S.game.balance = 600
	W.buy:Click()
	assert(S.phase == "idle" and W.win:GetText() == L.NO_FUNDS_BUY, "not without the price")
	W.refill:Click()

	-- 12. Random rounds with gambles, skips, frame times 5..60 ms.
	for i = 1, 80 do
		W.spin:Click()
		ticks(20, function(k) return 0.005 + ((k * 7 + i) % 12) * 0.005 end)
		if i % 5 == 0 and S.phase == "round" then
			W.spin:Click()
		end
		settle()
		if W.offerRow:IsShown() and i % 2 == 0 then
			W.gamble:Click()
			if i % 4 == 0 then W.red:Click() else W.black:Click() end
			settle()
		end
		if S.game.balance < 100 then W.refill:Click() end
		shownMatches("random round " .. i)
	end

	-- /gs demo scripts the next solo spin to a free-game round.
	if W.offerRow:IsShown() then W.take:Click() end
	W.refill:Click()
	stub.slash("/gs", "demo")
	W.spin:Click()
	assert(S.result and S.result.round and S.result.round.free, "demo round has free games")
	settle()
	shownMatches("demo round")

	-- Minimap button: created at login, left click toggles the window, dragging moves it around
	-- the edge, /gs minimap hides and shows it.
	local MB = ns.MinimapButton
	MB.update()
	local b = assert(MB.widget, "minimap button created")
	assert(b:IsShown(), "shown by default")
	local shown = W.frame:IsShown()
	b:Click("LeftButton")
	assert(W.frame:IsShown() ~= shown, "left click toggles the window")
	b:Click("LeftButton")
	b:GetScript("OnEnter")(b)
	assert(stub.tooltip and stub.tooltip.text == L.TITLE and stub.tooltip.lines >= 2, "tooltip")
	b:GetScript("OnLeave")(b)
	stub.cursor = { 1000, 800 } -- straight above the minimap centre
	b:GetScript("OnDragStart")(b)
	b:GetScript("OnUpdate")(b, 0.1)
	b:GetScript("OnDragStop")(b)
	assert(b:GetScript("OnUpdate") == nil, "drag ended")
	assert(math.abs(GuildSlotsDB.minimap.angle - 90) < 1e-9, "dragged to the top")
	local _, _, _, x, y = b:GetPoint(1)
	assert(math.abs(x) < 1e-9 and math.abs(y - 80) < 1e-9, "placed on the edge at the top")
	stub.slash("/gs", "minimap")
	assert(not b:IsShown() and GuildSlotsDB.minimap.hide == true, "/gs minimap hides it")
	stub.slash("/gs", "minimap")
	assert(b:IsShown(), "and shows it again")

	assert(#stub.blocked == 0, "protected call outside a hardware event")
	local unknown = {}
	for k in pairs(stub.unknown) do unknown[#unknown + 1] = k end
	table.sort(unknown)
	return unknown
end

for _, run in ipairs({ { "enUS" }, { "deDE" }, { "enUS", true } }) do
	local locale, lean = run[1], run[2]
	local name = locale .. (lean and " without optional API" or "")
	local ok, res = xpcall(function() return scenario(locale, lean) end, debug.traceback)
	if ok then
		io.write("smoke ", name, ": ok")
		if #res > 0 then io.write(" (unmodelled methods, no-ops: ", table.concat(res, ", "), ")") end
		io.write("\n")
	else
		failures = failures + 1
		io.write("smoke ", name, ": FAIL\n", res, "\n")
	end
end
os.exit(failures == 0 and 0 or 1)
