local m = require("mochi")
local i18n = require("leetcode.i18n")
local kit = require("leetcode.ui.kit")
local statistics = require("leetcode.api.stats")

local BAR_WIDTH = 16

local data = m.signal(nil)

---@class leet.ui.solved
local M = {}

--- What the solved stats came back as, once they did.
M.data = data

---@param done? function called once it came back, errors included
function M.fetch(done)
	statistics.solved(function(res, err)
		if done then
			done()
		end
		if err then
			return Mochi.log.error(err)
		end
		data(res)
	end)
end

--- Solved and total counts of a difficulty.
---@param difficulty string
---@return { solved: integer, total: integer }
function M.stat_of(difficulty)
	local res = data()
	local stat = { solved = 0, total = 0 }

	for _, item in ipairs(res and res.submit_stats.acSubmissionNum or {}) do
		if item.difficulty == difficulty then
			stat.solved = item.count
		end
	end
	for _, item in ipairs(res and res.questions_count or {}) do
		if item.difficulty == difficulty then
			stat.total = item.count
		end
	end
	return stat
end

--- A difficulty: its name and count on one line, and a bar of how much of it
--- is solved below, `width` wide.
local function Difficulty(difficulty, index, width)
	local delay = 150 + index * 120
	local stat = m.memo(function()
		return M.stat_of(difficulty)
	end)
	local solved = kit.counter(function()
		return stat().solved
	end, { delay = delay, instant = Leet.menu.settled() })
	local function share()
		local current = stat()
		return current.total > 0 and current.solved / current.total or 0
	end

	return m.block({
		width = width,
		m.flex({
			justify = "between",
			white_space = "nowrap",
			m.inline(i18n.difficulty(difficulty), "leetcode_" .. difficulty:lower()),
			m.inline({
				m.inline(function()
					return tostring(math.floor(solved() + 0.5))
				end, "leetcode_strong"),
				m.inline(function()
					return "/" .. stat().total
				end, "leetcode_muted"),
				m.inline(function()
					return ("  %d%%"):format(math.floor(share() * 100 + 0.5))
				end, "leetcode_muted"),
			}),
		}),
		kit.Bar({
			width = width,
			delay = delay,
			instant = Leet.menu.settled(),
			style = "leetcode_bar_" .. difficulty:lower(),
			value = share,
		}),
	})
end

--- The room between the difficulties when they stand side by side.
local GAP = 4

---@param props { width: integer, columns?: boolean, grow?: number }
M.Solved = m.component(function(props)
	-- The room inside the card's padding.
	local inner = math.max((props.width or 0) - 4, BAR_WIDTH)
	local each = props.columns and math.floor((inner - 2 * GAP) / 3) or inner
	if not data() then
		M.fetch()
	end

	local total = kit.counter(function()
		return M.stat_of("All").solved
	end, { instant = Leet.menu.settled() })

	return kit.HoverCard({
		width = props.width,
		grow = props.grow,
		m.flex({
			justify = "between",
			margin_bottom = 1,
			m.inline(i18n.status("ac"), "leetcode_muted"),
			m.inline({
				m.inline(function()
					return tostring(math.floor(total() + 0.5))
				end, "leetcode_strong"),
				m.inline(function()
					return " / " .. M.stat_of("All").total
				end, "leetcode_muted"),
			}),
		}),
		m.flex({
			direction = props.columns and "row" or "column",
			justify = "between",
			spacing = props.columns and GAP or 1,
			Difficulty("Easy", 1, each),
			Difficulty("Medium", 2, each),
			Difficulty("Hard", 3, each),
		}),
	})
end)

return M
