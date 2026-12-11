--- Before there is a user: one card that walks through signing in, with the
--- cookie typed into it rather than a prompt at the bottom of the screen. It
--- says as the cookie is pasted whether it holds what LeetCode needs, and why
--- signing in failed, where the cookie is.

local m = require("mochi")
local i18n = require("leetcode.i18n")
local kit = require("leetcode.ui.kit")
local config = require("leetcode.config")
local Frame = require("leetcode.ui.menu.dashboard.frame")

--- The two parts of the cookie LeetCode needs, as the cookie names them.
local PARTS = { "csrftoken", "LEETCODE_SESSION" }

---@param value string
---@param name string
---@return boolean
local function has(value, name)
	local found = value:match(name .. "=([^;%s]+)")
	return found ~= nil and found ~= ""
end

--- The page to sign in on, on the site the user is set up for.
---@return string
local function login_url()
	return ("https://leetcode.%s/accounts/login/"):format(config.domain)
end

--- One step of the way, its number in a pill.
local function Step(n, text, extra)
	return m.flex({
		white_space = "nowrap",
		justify = "between",
		m.inline({
			m.inline(" " .. n .. " ", "leetcode_tab"),
			m.inline("  "),
			m.inline(text, "leetcode_strong"),
		}),
		extra,
	})
end

--- Whether each part of the cookie is there yet.
local function Checks(value)
	return function()
		local text = value()
		local children = {}
		for i, name in ipairs(PARTS) do
			local ok = has(text, name)
			if i > 1 then
				children[#children + 1] = m.inline("   ")
			end
			children[#children + 1] = m.inline(
				(ok and kit.icons.check or kit.icons.dot) .. " ",
				ok and "leetcode_status_ok" or "leetcode_muted"
			)
			children[#children + 1] = m.inline(name, ok and "leetcode_strong" or "leetcode_muted")
		end
		return m.inline(children)
	end
end

---@param props { width: integer }
return m.component(function(props)
	local cookie = require("leetcode.cache.cookie")
	local cmd = require("leetcode.cmd")

	local value = m.signal("")
	local err = m.signal(nil)
	local busy, start = kit.use_task()
	local input

	local function focus()
		if input and not m.untrack(busy) then
			input.focus()
		end
	end

	local function open_browser()
		vim.ui.open(login_url())
	end

	local function submit(text)
		text = vim.trim(text or m.untrack(value))
		if text == "" then
			return focus()
		end
		for _, name in ipairs(PARTS) do
			if not has(text, name) then
				err(i18n.sign_in_missing(name))
				return
			end
		end
		if input then
			input.blur()
		end
		err(nil)
		start(function(task)
			cookie.set(text, function(e)
				if task.cancelled() then
					return
				end
				task.done()
				if e then
					err(e)
				else
					Mochi.log.info("Sign-in successful")
					cmd.start_user_session()
				end
			end)
		end)
	end

	m.use_key("i", focus, { nowait = true, desc = i18n.key_sign_in_type })
	--- Signs in with the cookie in the clipboard, or else the unnamed register.
	m.use_key("p", function()
		local ok, clip = pcall(vim.fn.getreg, "+")
		local text = vim.trim(ok and clip ~= "" and clip or vim.fn.getreg("\""))
		value(text)
		submit(text)
	end, { nowait = true, desc = i18n.key_sign_in_paste })
	m.use_key("o", open_browser, { nowait = true, desc = i18n.key_sign_in_open })
	m.use_key("q", function()
		require("leetcode").stop()
	end, { nowait = true, desc = i18n.key_quit })

	-- The frame's padding, its spine and the box of the input take their cells.
	local inner = props.width - 4 - 3

	return m.block({
		width = props.width,
		Frame({
			selected = function()
				return true
			end,
			width = props.width,
			style = "leetcode_daily",
			children = {
				m.flex({
					justify = "between",
					white_space = "nowrap",
					m.inline(kit.icons.code .. " " .. i18n.sign_in_card, "leetcode_accent"),
					m.inline(i18n.sign_in_local, "leetcode_muted"),
				}),
				m.block(" "),
				Step(
					1,
					i18n.sign_in_step_browser,
					m.inline({
						kit.Key("o"),
						m.inline(" leetcode." .. config.domain, "leetcode_muted"),
					})
				),
				m.block(" "),
				Step(2, i18n.sign_in_step_copy),
				m.block({
					padding = { 0, 0, 0, 5 },
					m.inline(i18n.sign_in_step_copy_hint, "leetcode_muted"),
				}),
				m.block(" "),
				Step(3, i18n.sign_in_step_paste),
				m.block(" "),
				m.input({
					width = inner,
					border = "rounded",
					border_style = "leetcode_muted",
					focus_border_style = "leetcode_accent",
					white_space = "nowrap",
					mask = true,
					esc = "blur",
					value = value,
					placeholder = "csrftoken=…; LEETCODE_SESSION=…",
					disabled = busy,
					on_change = function()
						err(nil)
					end,
					on_submit = submit,
					ref = function(handle)
						input = handle
					end,
				}),
				m.flex({
					padding = { 0, 1 },
					justify = "between",
					white_space = "nowrap",
					function()
						if busy() then
							return kit.Loading(i18n.signing_in)
						end
						local e = err()
						if e then
							return m.inline(kit.icons.cross .. " " .. e, "leetcode_status_error")
						end
						return Checks(value)
					end,
					function()
						return m.inline(
							i18n.sign_in_submit,
							busy() and "leetcode_muted" or "leetcode_key"
						)
					end,
				}),
			},
		}),
		m.flex({
			margin_top = 1,
			padding = { 0, 1 },
			justify = "between",
			white_space = "nowrap",
			m.flex({
				spacing = 3,
				m.inline({ kit.Key("i"), m.inline(" " .. i18n.sign_in_desc, "leetcode_muted") }),
				m.inline({ kit.Key("p"), m.inline(" " .. i18n.sign_in_paste, "leetcode_muted") }),
			}),
			m.inline({ kit.Key("q"), m.inline(" " .. i18n.quit_hint, "leetcode_muted") }),
		}),
	})
end)
