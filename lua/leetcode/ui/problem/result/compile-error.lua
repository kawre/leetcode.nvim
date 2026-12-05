local m = require("mochi")
local util = require("leetcode.util")

---@param props { item: lc.compile_error }
local CompileError = m.component(function(props)
	return m.block({
		padding = { 0, 3 },
		style = "leetcode_error",
		children = util.map(vim.split(props.item.full_compile_error, "\n"), function(line)
			return m.block(line)
		end),
	})
end)

return CompileError
