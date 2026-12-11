---@module 'mini.test'

local helpers = dofile("tests/helpers.lua")
local new_set = MiniTest.new_set
local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = new_set({
	hooks = {
		pre_case = function()
			helpers.boot(child)
		end,
		post_once = function()
			child.stop()
		end,
	},
})

T["snow"] = new_set()

T["snow"]["moves flakes downward and wraps within bounds"] = function()
	child.lua([[
		snow = require("leetcode-plugins.menu_background.backgrounds.snow")
		flake = {
			x = 5,
			y = 2,
			speed = 4,
			drift = 1,
			amp = 0,
			freq = 0,
			phase = 0,
			glyph = "*",
			style = "leetcode_snow_near",
			depth = 3,
		}
		c0, r0 = snow.position(flake, 0, 20, 10)
		c1, r1 = snow.position(flake, 1, 20, 10)
		c2, r2 = snow.position(flake, 3, 20, 10)
	]])
	eq(child.lua_get("{ c0, r0 }"), { 5, 2 })
	eq(child.lua_get("{ c1, r1 }"), { 6, 6 })
	eq(child.lua_get("{ c2, r2 }"), { 8, 4 })
end

T["snow"]["renders by default and animates with zero layouts"] = function()
	child.lua([[
		if not m.canvas then
			_G.skipped = true
			return
		end
		Mochi.animate.enabled = true
		Mochi.animate.manual = true
		_G.cookie = { csrftoken = "x" }
		menu = require("leetcode.ui.menu")
		menu.win.buf = vim.api.nvim_get_current_buf()
		menu.win:show()
		menu.render()
		vim.wait(100, function() reactive.flush(); return menu.page() ~= "loading" end, 5)
		reactive.flush()

		before_marks = #vim.tbl_filter(function(mark)
			return vim.startswith(mark[4].hl_group, "MochiCanvas_")
		end, menu.view:highlights())

		-- Let intro animations settle, then confirm snow redraws with zero layouts.
		for _ = 1, 20 do
			Mochi.animate.tick(100)
			reactive.flush()
		end
		before_text = table.concat(buffer_text(menu.win.buf), "\n")
		Mochi.animate.tick(250)
		reactive.flush()
		tick_layouts = menu.view.stats.layouts
		after_text = table.concat(buffer_text(menu.win.buf), "\n")
		after_marks = #vim.tbl_filter(function(mark)
			return vim.startswith(mark[4].hl_group, "MochiCanvas_")
		end, menu.view:highlights())
		has_dashboard = contains(menu.win.buf, "leetcode.nvim")
	]])
	if child.lua_get("_G.skipped == true") then
		return
	end
	eq(child.lua_get("before_marks > 0"), true)
	eq(child.lua_get("after_marks > 0"), true)
	eq(child.lua_get("before_text ~= after_text"), true)
	eq(child.lua_get("tick_layouts"), 0)
	eq(child.lua_get("has_dashboard"), true)
end

T["snow"]["piles landed snow into a drift along the bottom"] = function()
	child.lua([[
		if not m.canvas then
			_G.skipped = true
			return
		end
		local canvas = require("mochi.view.canvas")
		local snow = require("leetcode-plugins.menu_background.backgrounds.snow")
		local drift = snow.drift_fit({}, 20, 30)
		caps_ok = true
		for col = 0, 19 do
			if drift.caps[col] <= 0 or drift.caps[col] > 3 then
				caps_ok = false
			end
		end

		-- Snow slides off a steep column onto its lower neighbour.
		drift.heights[5] = 1
		snow.deposit(drift, 5, 0.3)
		slid = drift.heights[5] == 1 and (drift.heights[4] > 0 or drift.heights[6] > 0)

		-- No column grows past its ceiling.
		for _ = 1, 500 do
			snow.deposit(drift, 10, 0.3)
		end
		capped = true
		for col = 0, 19 do
			if drift.heights[col] > drift.caps[col] + 1e-9 then
				capped = false
			end
		end

		local ctx = canvas.context(20, 30)
		snow.draw_drift(ctx, drift, snow.palette())
		local bottom = table.concat(ctx.chars, "", 29 * 20 + 1, 30 * 20)
		bottom_full = bottom:find("█", 1, true) ~= nil
		top_empty = vim.trim(table.concat(ctx.chars, "", 1, 20)) == ""

		-- Shrinking keeps the snow within the new ceilings.
		snow.drift_fit(drift, 10, 10)
		shrunk = drift.heights[15] == nil and drift.heights[0] <= drift.caps[0]
	]])
	if child.lua_get("_G.skipped == true") then
		return
	end
	eq(child.lua_get("caps_ok"), true)
	eq(child.lua_get("slid"), true)
	eq(child.lua_get("capped"), true)
	eq(child.lua_get("bottom_full"), true)
	eq(child.lua_get("top_empty"), true)
	eq(child.lua_get("shrunk"), true)
end

T["snow"]["flakes land on the drift and vanish until they wrap"] = function()
	child.lua([[
		if not m.canvas then
			_G.skipped = true
			return
		end
		local canvas = require("mochi.view.canvas")
		local snow = require("leetcode-plugins.menu_background.backgrounds.snow")
		local ctx = canvas.context(20, 10)
		local flake = {
			x = 5, y = 0, speed = 1, drift = 0, amp = 0, freq = 0, phase = 0,
			glyph = "*", style = "snow_near", depth = 3,
		}
		local flakes = { flake }
		for _ = 2, 12 do
			flakes[#flakes + 1] = { x = 0, y = 0, speed = 0, drift = 0, amp = 0, freq = 0,
				phase = 0, glyph = " ", style = "snow_far", depth = 1 }
		end
		state = { next_at = math.huge }
		snow.draw(ctx, flakes, 9, snow.palette(), state)
		landed = flake.landed == 0 and state.drift.heights[5] > 0
		ctx:clear()
		snow.draw(ctx, flakes, 9.5, snow.palette(), state)
		hidden = table.concat(ctx.chars):find("*", 1, true) == nil
		ctx:clear()
		snow.draw(ctx, flakes, 10.5, snow.palette(), state)
		back = table.concat(ctx.chars):find("*", 1, true) ~= nil
	]])
	if child.lua_get("_G.skipped == true") then
		return
	end
	eq(child.lua_get("landed"), true)
	eq(child.lua_get("hidden"), true)
	eq(child.lua_get("back"), true)
end

T["snow"]["draws flying reindeer across the canvas and retires them offscreen"] = function()
	child.lua([[
		if not m.canvas then
			_G.skipped = true
			return
		end
		local canvas = require("mochi.view.canvas")
		local snow = require("leetcode-plugins.menu_background.backgrounds.snow")
		local ctx = canvas.context(40, 12)
		local palette = snow.palette()
		local herd = {
			dir = 1,
			speed = 10,
			base_y = 3,
			started = 0,
			width = 40,
			members = { { offset_x = 0, offset_y = 0, bob_phase = 0, rudolph = true } },
		}
		mid_alive = snow.draw_reindeer(ctx, herd, 2, palette)
		has_antlers = table.concat(ctx.chars):find("\\Y/", 1, true) ~= nil
		has_nose = false
		local nose_id = require("mochi.view.hl").id(palette.reindeer_nose)
		for _, id in ipairs(ctx.hls) do
			if id == nose_id then
				has_nose = true
				break
			end
		end
		ctx:clear()
		done_alive = snow.draw_reindeer(ctx, herd, 20, palette)
	]])
	if child.lua_get("_G.skipped == true") then
		return
	end
	eq(child.lua_get("mid_alive"), true)
	eq(child.lua_get("has_antlers"), true)
	eq(child.lua_get("has_nose"), true)
	eq(child.lua_get("done_alive"), false)
end

T["snow"]["leaves snow unloaded when the background is disabled"] = function()
	child.lua([[
		local config = require("leetcode.config")
		config.apply({ plugins = { menu_background = false } })
		Mochi.animate.enabled = true
		Mochi.animate.manual = true
		_G.cookie = { csrftoken = "x" }
		menu = require("leetcode.ui.menu")
		menu.win.buf = vim.api.nvim_get_current_buf()
		menu.win:show()
		menu.render()
		vim.wait(100, function() reactive.flush(); return menu.page() ~= "loading" end, 5)
		reactive.flush()

		snow_marks = #vim.tbl_filter(function(mark)
			return vim.startswith(mark[4].hl_group, "MochiCanvas_")
		end, menu.view:highlights())
	]])
	eq(child.lua_get("snow_marks"), 0)
	eq(child.lua_get("#require(\"leetcode.config\").menu_backgrounds"), 0)
	eq(
		child.lua_get(
			"package.loaded[\"leetcode-plugins.menu_background.backgrounds.snow\"] == nil"
		),
		true
	)
end

T["snow"]["leaves the canvas unloaded when animations are disabled"] = function()
	child.lua([[
		local config = require("leetcode.config")
		local background = config.menu_backgrounds[1]
		local size = function() return 10 end
		inactive = background({ width = size, height = size }) == nil
	]])
	eq(child.lua_get("inactive"), true)
	eq(
		child.lua_get(
			"package.loaded[\"leetcode-plugins.menu_background.backgrounds.snow\"] == nil"
		),
		true
	)
end

return T
