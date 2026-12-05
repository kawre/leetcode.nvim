--- What leetcode.nvim needs besides Neovim: mochi.nvim, the library it draws
--- its UI with, at a version it works with, with its engine built.
local M = {}

--- The mochi.nvim API range used by leetcode.nvim.
M.mochi = ">=0.10.0"

--- How to get mochi.nvim, for every way of installing it.
local INSTALL = table.concat({
	"mochi.nvim is the new name of markup.nvim: if you have markup.nvim, replace it.",
	"lazy.nvim installs it by itself on the next start of Neovim.",
	"With another plugin manager, add https://github.com/kawre/mochi.nvim and run",
	"`nvim -l build.lua` in its directory to install the engine.",
	"To stay on the version before it, pin leetcode.nvim to the tag v0.3.1.",
}, "\n")

--- Loads a module, for tests to replace.
---@param name string
---@return boolean ok, any module
function M.load(name)
	return pcall(require, name)
end

--- What is missing, or nil when mochi.nvim is ready.
---@return string?
function M.check()
	-- mochi.config needs no engine, so it says the version of a plugin whose
	-- engine is not built yet.
	local ok, config = M.load("mochi.config")
	if not ok then
		return "leetcode.nvim now needs mochi.nvim, which it draws its UI with.\n" .. INSTALL
	end

	if not config.supports(M.mochi) then
		return ("leetcode.nvim requires mochi.nvim %s (installed: %s)."):format(
			M.mochi,
			config.version
		)
	end

	local built, err = M.load("mochi.core")
	if not built then
		return "mochi.nvim is there, but not its engine. Run `nvim -l build.lua` in the "
			.. "directory of mochi.nvim, or update it with your plugin manager.\n"
			.. tostring(err)
	end
end

--- Says what is missing, once per session, and whether mochi.nvim is ready.
---@return boolean
function M.ensure()
	local problem = M.check()
	if problem and not M.said then
		M.said = true
		vim.notify(
			problem .. "\nSee :checkhealth leetcode",
			vim.log.levels.ERROR,
			{ title = "leetcode.nvim" }
		)
	end
	return problem == nil
end

return M
