local log = require("leetcode.logger")
local t = require("leetcode.translator")
local question_picker = require("leetcode.picker.question")
local pick = require("fff")

---@param questions lc.cache.Question[]
return function(questions, opts)
    local question_items = question_picker.items(questions, opts)

    local items = vim.tbl_map(function(item)
        return {
            entry = item.entry,
            text = question_picker.ordinal(item.value),
            value = item.value,
        }
    end, question_items)

    local chosen = pick.pick({
        items = items,
        title = t("Select a Question"),
        width = question_picker.width,
        height = question_picker.height,
    })

    if chosen == nil then
        return log.warn("No selection")
    end

    question_picker.select(chosen.value)
end
