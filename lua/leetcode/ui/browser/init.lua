--- Browses every problem from the menu, in a column beside it. Filters stay
--- pinned in their own window, so they remain real buttons while the list scrolls.
---
--- The list is a `Mochi.picker`, drawn into these windows: it moves, scrolls
--- and searches as every picker does, counts and the mouse wheel included,
--- with the filters, the rows and the search field of the browser's own.

local i18n = require("leetcode.i18n")
local m = require("mochi")
local reactive = require("mochi.reactive")
local kit = require("leetcode.ui.kit")
local filter = require("leetcode.ui.browser.filter")
local ui = require("leetcode.ui.util")

local animate = Mochi.animate
local api = vim.api

-- The padding, the search field, the tiles, the statuses and the names of the
-- columns, with a line between each.
local FILTERS_HEIGHT = 14
local WIDTH = 0.5

---@class leet.ui.browser
---@field layout? mochi.layout
local M = {}

local difficulties = {
	{
		value = "all",
		title = function()
			return i18n.difficulty("All")
		end,
	},
	{
		value = "easy",
		title = function()
			return i18n.difficulty("Easy")
		end,
		lhs = "e",
		kind = "easy",
	},
	{
		value = "medium",
		title = function()
			return i18n.difficulty("Medium")
		end,
		lhs = "m",
		kind = "medium",
	},
	{
		value = "hard",
		title = function()
			return i18n.difficulty("Hard")
		end,
		lhs = "H",
		kind = "hard",
	},
}

local statuses = {
	{
		value = "all",
		title = function()
			return i18n.any
		end,
	},
	{
		value = "ac",
		title = function()
			return i18n.status("ac")
		end,
		lhs = "s",
	},
	{
		value = "notac",
		title = function()
			return i18n.status("notac")
		end,
		lhs = "x",
	},
	{
		value = "todo",
		title = function()
			return i18n.todo
		end,
		lhs = "o",
	},
}

--- The style of a part of a filter: its own while the filter is off, the
--- filter's tint while it is on, and lifted under the mouse.
local function part(active, hovered, idle, on, lifted)
	return function()
		if active() then
			return on
		end
		return hovered() and lifted or idle
	end
end

--- A filter that can be pressed: text with its count and key, and a chip tinted
--- by its color while it is on. Pressing it again turns it off.
local Choice = m.component(function(props)
	local hovered = m.signal(false)
	local on = "leetcode_chip_" .. (props.kind and props.kind .. "_" or "") .. "active"

	return m.inline({
		click = "double",
		on_press = props.press,
		on_hover = hovered,
		white_space = "nowrap",
		style = part(props.active, hovered, "leetcode_chip", on, "leetcode_chip_hover"),
		m.inline(" " .. (type(props.title) == "function" and props.title() or props.title)),
		props.count and m.inline({
			style = part(props.active, hovered, "leetcode_dim", on, "leetcode_chip_hover"),
			function()
				return " " .. props.count()
			end,
		}),
		m.inline(" "),
		props.lhs and m.inline({
			style = part(props.active, hovered, "leetcode_key", on, "leetcode_chip_key_hover"),
			props.lhs .. " ",
		}),
	})
end)

--- A difficulty as a tile, as on the dashboard: its name and key, how many of
--- its problems are solved, and a bar of that. Pressing it shows only those,
--- and pressing it again shows every difficulty.
local Tile = m.component(function(props)
	local state, option = props.state, props.option
	local kind = option.kind
	local stat = state.counts[kind]
	local share = stat.total > 0 and stat.solved / stat.total or 0
	local hovered = m.signal(false)
	local function active()
		return state.difficulty() == option.value
	end

	return m.block({
		grow = 1,
		basis = 0,
		click = "double",
		on_press = function()
			state.difficulty(active() and "all" or option.value)
		end,
		on_hover = hovered,
		border = "half",
		padding = { 0, 1 },
		style = part(
			active,
			hovered,
			"leetcode_surface",
			"leetcode_tile_" .. kind,
			"leetcode_row_active"
		),
		m.flex({
			justify = "between",
			white_space = "nowrap",
			m.inline(option.title(), "leetcode_" .. kind .. "_bold"),
			m.inline(option.lhs, "leetcode_key"),
		}),
		m.flex({
			justify = "between",
			white_space = "nowrap",
			m.inline({
				m.inline(tostring(stat.solved), "leetcode_strong"),
				m.inline("/" .. stat.total, "leetcode_muted"),
			}),
			m.inline(("%d%%"):format(math.floor(share * 100 + 0.5)), "leetcode_muted"),
		}),
		m.progress({
			width = "full",
			value = share,
			style = "leetcode_bar_" .. kind,
			track = "leetcode_track",
		}),
	})
end)

--- The search field: an input across the top, lighter while selected, and
--- lighter still with a bar of the accent beside it while typing. Typing
--- filters on every key, and the list's keys move the selection meanwhile.
local SearchField = m.component(function(props)
	local state = props.state
	local hovered = m.signal(false)

	local light = m.animated(0, { duration = 120 })
	local bar = m.animated(0, { duration = 120 })
	m.effect(function()
		local typing = state.typing()
		-- The cursor of the filters hovers the field only while it is there.
		light(typing and 1 or hovered() and state.in_filters() and 0.5 or 0)
		bar(typing and 1 or 0)
	end)

	local field = kit.color("leetcode_input", "bg")
	local focused = kit.color("leetcode_input_focus", "bg")
	local fill = animate.tint({ bg = field }, { bg = focused }, light)
	-- A half block inside the fill, which at rest has the color of the fill.
	local edge = animate.tint({ fg = field }, { fg = kit.color("leetcode_accent", "fg") }, bar)

	return m.flex({
		click = "double",
		on_press = state.search,
		on_hover = hovered,
		white_space = "nowrap",
		style = fill,
		m.block({
			width = 1,
			shrink = 0,
			m.block("▌", edge),
			m.block("▌", edge),
			m.block("▌", edge),
		}),
		m.flex({
			grow = 1,
			padding = { 1, 1 },
			m.inline({ shrink = 0, m.inline(kit.icons.search .. " ", "leetcode_accent") }),
			m.input({
				grow = 1,
				basis = 0,
				value = state.query,
				placeholder = i18n.search_problems,
				placeholder_style = "leetcode_muted",
				focus_style = fill,
				-- <Esc>, or jk from a plugin, goes to Normal mode in the field, for
				-- Vim's motions on the query, and a second <Esc> to the list.
				esc = "normal",
				click = "double",
				ref = function(handle)
					state.input = handle
				end,
				on_focus = function()
					state.typing(true)
					state.typing_keys()
				end,
				on_blur = function()
					state.typing(false)
					state.restore_keys()
					vim.schedule(function()
						if M.picker and not M.picker.closed and M.is_open() then
							M.picker:focus_list()
						end
					end)
				end,
				on_submit = function()
					state.input.blur()
					M.picker:confirm()
				end,
			}, fill),
			m.inline({
				shrink = 0,
				margin_left = 2,
				m.inline(function()
					-- The count matters once anything narrows the list, the hint before.
					local everything = #state.filtered() == #state.problems
					if everything and state.query() == "" and not state.typing() then
						return m.inline({
							m.inline("i ", "leetcode_key"),
							m.inline(i18n.to_search, "leetcode_muted"),
						})
					end
					return m.inline({
						m.inline(tostring(#state.filtered()), "leetcode_strong"),
						m.inline(i18n.of_total(#state.problems), "leetcode_muted"),
					})
				end),
			}),
		}),
	})
end)

--- The names of the list's columns, over the columns: the title past the
--- marker and the number, the acceptance over its percentages.
local function Columns()
	return m.flex({
		justify = "between",
		white_space = "nowrap",
		m.inline({
			shrink = 1,
			overflow_x = "hidden",
			m.inline(("%6s  "):format("#"), "leetcode_dim"),
			m.inline(i18n.column_title, "leetcode_dim"),
		}),
		m.inline({
			shrink = 0,
			margin_left = 2,
			-- Ends where the percentages do, and leaves the difficulty's cells.
			m.inline(i18n.column_acceptance, "leetcode_dim"),
			m.inline((" "):rep(7)),
		}),
	})
end

local Filters = m.component(function(props)
	local state = props.state

	--- How many problems a status would leave, with the other filters as they are.
	local function count(status)
		return function()
			return #filter.apply(state.problems, {
				difficulty = state.difficulty(),
				status = status,
				free = state.free(),
				query = "",
			})
		end
	end

	local tiles = {}
	for _, option in ipairs(difficulties) do
		if option.kind then
			tiles[#tiles + 1] = Tile({ state = state, option = option })
		end
	end

	local chips = {}
	for _, option in ipairs(statuses) do
		if option.lhs then
			chips[#chips + 1] = Choice({
				title = option.title,
				lhs = option.lhs,
				count = count(option.value),
				active = function()
					return state.status() == option.value
				end,
				press = function()
					state.status(state.status() == option.value and "all" or option.value)
				end,
			})
		end
	end

	return m.block({
		padding = { 0, 2 },
		padding_top = 1,
		SearchField({ state = state }),
		m.flex({ spacing = 2, margin_top = 1, tiles }),
		m.flex({
			margin_top = 1,
			justify = "between",
			white_space = "nowrap",
			m.flex({ spacing = 1, chips }),
			Choice({
				title = function()
					return (state.free() and "● " or "○ ") .. i18n.free
				end,
				lhs = "f",
				active = state.free,
				press = state.toggle_free,
			}),
		}),
		m.block({ margin_top = 1, Columns() }),
	})
end)

--- What the keys do, along the bottom.
local function Hints()
	local hints = {
		{ "↵", i18n.hint_open },
		{ "i", i18n.hint_search },
		{ "r", i18n.hint_random },
		{ "⇥", i18n.hint_filters },
		{ "q", i18n.hint_close },
	}
	return m.flex({
		padding = { 0, 2 },
		spacing = 3,
		white_space = "nowrap",
		vim.tbl_map(function(hint)
			return m.inline({
				m.inline(hint[1] .. " ", "leetcode_key"),
				m.inline(hint[2], "leetcode_dim"),
			})
		end, hints),
	})
end

--- A row of the list. Rows show only while they fit, so what one is doing, such
--- as opening its problem, is kept in the state rather than in the row.
---@param state table
local function Row(state, problem, ctx)
	local config = require("leetcode.config")
	local status = config.icons.hl.status[problem.status]
	local locked = problem.paid_only and not config.auth.is_premium
	local marker = locked and config.icons.lock or (status and status[1] or " ")
	local number = (" %5s  "):format(problem.frontend_id)
	local rate = ("  %5.1f%%  "):format(problem.ac_rate or 0)
	return m.flex({
		style = ctx.selected and "leetcode_row_active" or nil,
		justify = "between",
		white_space = "nowrap",
		m.inline({
			shrink = 1,
			overflow_x = "hidden",
			text_overflow = "󰇘",
			m.inline(ctx.selected and "▌" or " ", "leetcode_accent"),
			m.inline(function()
				if state.busy()[problem.title_slug] then
					return kit.Loader("leetcode_accent")
				end
				return m.inline(marker, locked and "leetcode_medium" or status and status[2])
			end),
			m.inline(number, "leetcode_muted"),
			m.inline(function()
				local title = Leet.util.translate(problem.title, problem.title_cn)
				return vim.tbl_map(function(span)
					return m.inline(span[1], span[2])
				end, filter.highlight(title, state.query()))
			end),
		}),
		m.inline({
			shrink = 0,
			-- As far from the edge as the filters above, past the scrollbar.
			margin_right = 2,
			m.inline(rate, "leetcode_muted"),
			-- Six cells, which a difficulty in Chinese takes fewer bytes than.
			m.inline({
				width = 6,
				m.inline(i18n.difficulty(problem.difficulty), ui.diff_to_hl(problem.difficulty)),
			}),
		}),
	})
end

---@param problems leet.cache.problem[]
local function create_state(problems)
	local state = {
		problems = problems,
		difficulty = m.signal("all"),
		status = m.signal("all"),
		free = m.signal(false),
		typing = m.signal(false),
		-- Whether the filters have the cursor.
		in_filters = m.signal(false),
		-- The problems being opened, by slug, each with its loader in its row.
		busy = m.signal({}),
	}

	-- How many problems of each difficulty there are, and how many are solved.
	state.counts = {}
	for _, kind in ipairs({ "easy", "medium", "hard" }) do
		state.counts[kind] = { total = 0, solved = 0 }
	end
	for _, problem in ipairs(problems) do
		local stat = state.counts[problem.difficulty:lower()]
		if stat then
			stat.total = stat.total + 1
			stat.solved = stat.solved + (problem.status == "ac" and 1 or 0)
		end
	end

	function state.toggle_free()
		state.free(not state.free())
	end

	--- Matches for the query and every filter, as the picker wants them.
	function state.match(items, query)
		return vim.tbl_map(
			function(problem)
				return { item = problem }
			end,
			filter.apply(items, {
				difficulty = state.difficulty(),
				status = state.status(),
				free = state.free(),
				query = query,
			})
		)
	end

	return state
end

--- Goes to the filters on purpose, which moving between windows does not.
function M.focus_filters()
	if M.filters and M.filters:valid() then
		M.entering_filters = true
		M.filters:focus()
	end
end

function M.is_open()
	return M.layout ~= nil and M.layout:valid()
end

---@param problems leet.cache.problem[]
function M.open(problems)
	if M.is_open() then
		return M.list:focus()
	end

	local state = create_state(problems)

	--- Opens a problem, with a loader in its row until it does.
	---@param problem leet.cache.problem
	---@param from_row? boolean false for one that was not picked from a row
	state.open = function(problem, from_row)
		local slug = problem.title_slug
		if state.busy()[slug] then
			return
		end

		local task
		if from_row == false then
			-- Nothing on screen started it, so the corner shows it, and closing
			-- the browser meanwhile means it is not wanted.
			local close = require("leetcode.ui.toast")(
				require("leetcode.i18n").opening(
					Leet.util.translate(problem.title, problem.title_cn)
				)
			)
			local browser = M.list
			task = {
				cancelled = function()
					local gone = M.list ~= browser or not M.is_open()
					if gone then
						close()
					end
					return gone
				end,
				done = close,
			}
		else
			local picker = M.picker
			local function set(busy)
				local all = vim.deepcopy(state.busy())
				all[slug] = busy or nil
				state.busy(all)
			end
			set(true)
			task = {
				-- A browser closed meanwhile wants nothing opened.
				cancelled = function()
					return M.picker ~= picker or picker.closed
				end,
				done = function()
					if not picker.closed then
						set(false)
					end
				end,
			}
		end
		require("leetcode.cmd").open(problem, task)
	end

	M.picker = Mochi.picker.new({
		items = problems,
		filter = state.match,
		click = "double",
		-- It stays while a problem opens, and beside the menu.
		close_on_select = false,
		auto_close = false,
		esc = "normal",
		render = {
			row = function(entry, ctx)
				return Row(state, entry.item, ctx)
			end,
			empty = function()
				return m.block({ padding = { 2, 3 }, m.inline(i18n.no_matches, "leetcode_muted") })
			end,
		},
		on_select = function(problem)
			state.open(problem)
		end,
		-- q, <Esc> and the like close the picker, and the browser with it.
		on_close = function()
			M.close()
		end,
		-- Typing happens in the search field, among the filters.
		on_focus_input = function()
			if not state.input then
				return
			end
			if api.nvim_get_current_win() ~= M.filters.win then
				M.entering_filters = true
			end
			state.input.focus()
		end,
		keys = {},
	})
	state.query = M.picker.query
	state.filtered = M.picker.filtered
	state.search = function()
		M.picker:focus_input()
	end

	-- Keys that leave the text alone move the selection while typing, as in
	-- any picker: <C-n>, <C-p>, the arrows and the like.
	local own = { ["<Esc>"] = true, ["<C-c>"] = true, ["<CR>"] = true }
	-- Keys of the filters and the list that are Vim's own in the field's Normal
	-- mode: x deletes there rather than showing what was attempted. The input
	-- takes <Esc>, <CR>, <Tab> and o for itself, and gives them back.
	local vims = { "i", "a", "I", "A", "/", "q", "e", "m", "H", "s", "x", "f", "r" }
	local saved = {}
	state.restore_keys = function()
		local buf, maps = saved.buf, saved.maps
		saved = {}
		if buf and api.nvim_buf_is_valid(buf) then
			api.nvim_buf_call(buf, function()
				for _, map in ipairs(maps) do
					vim.fn.mapset("n", false, map)
				end
			end)
		end
	end
	state.typing_keys = function()
		local buf = api.nvim_get_current_buf()
		saved = { buf = buf, maps = {} }
		for _, map in ipairs(api.nvim_buf_get_keymap(buf, "n")) do
			if vim.tbl_contains(vims, map.lhs) then
				table.insert(saved.maps, map)
				pcall(vim.keymap.del, "n", map.lhs, { buffer = buf })
			end
		end
		for _, key in pairs(M.picker:keys("input")) do
			if key[1] == "i" and not own[key[2]] then
				vim.keymap.set("i", key[2], function()
					key[3]()
					reactive.flush()
				end, { buffer = buf, nowait = true })
			end
		end
	end

	local options = { show = false, minimal = true, wo = { winhighlight = "Normal:Normal" } }
	M.filters = Mochi.window(vim.tbl_extend("force", options, {}))
	M.list = Mochi.window(vim.tbl_extend("force", options, {}))
	M.footer = Mochi.window(vim.tbl_extend("force", options, {}))

	M.layout = Mochi.layout({
		wins = { filters = M.filters, list = M.list, footer = M.footer },
		show = false,
		layout = {
			box = "vertical",
			focusable = true,
			position = "right",
			width = WIDTH,
			{ win = "filters", height = FILTERS_HEIGHT },
			{ win = "list" },
			{ win = "footer", height = 1 },
		},
	})
	M.layout:show()

	-- Moving between windows lands on the list. The windows float over a split
	-- of the layout, which is what moving into the column reaches, and the
	-- filters are reached on purpose, with Tab.
	local function to_list(win)
		vim.schedule(function()
			if M.list and M.list:valid() and api.nvim_get_current_win() == win then
				M.picker:focus_list()
			end
		end)
	end

	M.layout.root:on("WinEnter", function()
		to_list(M.layout.root.win)
	end, { buf = true })

	M.footer:on("WinEnter", function()
		to_list(M.footer.win)
	end, { buf = true })

	M.filters:on("WinLeave", function()
		state.in_filters(false)
	end, { buf = true })

	M.filters:on("WinEnter", function()
		state.in_filters(true)
		if M.entering_filters then
			M.entering_filters = false
			return
		end
		to_list(M.filters.win)
	end, { buf = true })

	-- The marked row shows where the selection is.
	M.filters_view = Mochi.view(M.filters, { snap = true, hide_cursor = true })

	local keys = {
		f = state.toggle_free,
		["<Tab>"] = function()
			if api.nvim_get_current_win() == M.list.win then
				M.focus_filters()
			else
				M.picker:focus_list()
			end
		end,
		r = function()
			local filtered = M.picker.filtered()
			if #filtered > 0 then
				state.open(filtered[math.random(#filtered)].item, false)
			end
		end,
	}

	-- A filter key turns its filter off again, which is how to get back to all.
	local function toggles(options, signal)
		for _, option in ipairs(options) do
			if option.lhs then
				keys[option.lhs] = function()
					signal(signal() == option.value and "all" or option.value)
				end
			end
		end
	end
	toggles(difficulties, state.difficulty)
	toggles(statuses, state.status)
	for lhs, action in pairs(keys) do
		M.picker.opts.keys[lhs] = function()
			action()
			reactive.flush()
		end
	end

	M.picker:own(M.layout.root.win)
	M.picker:own(M.filters.win)
	M.picker:bind(M.filters.buf, "other")
	M.filters:map("n", "<CR>", function()
		M.filters_view:press()
	end, { desc = i18n.key_open })
	M.picker:attach_list(M.list)
	M.list_view = M.picker.view

	M.filters_view:render(Filters({ state = state }))
	M.footer_view = Mochi.view(M.footer, { hide_cursor = true })
	M.footer_view:render(Hints())
	M.picker:focus_list()
end

function M.close()
	if not M.is_open() or M.closing then
		return
	end
	M.closing = true

	-- Closing the picker comes back here, which then has nothing to do.
	local picker = M.picker
	if picker and not picker.closed then
		picker:close()
	end
	M.filters_view:destroy()
	M.footer_view:destroy()
	M.filters:close()
	M.footer:close()
	M.list:close()
	M.layout:close({ wins = false })
	M.layout = nil
	M.closing = false
end

return M
