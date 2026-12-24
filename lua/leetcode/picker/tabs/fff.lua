local log = require("leetcode.logger")
local t = require("leetcode.translator")
local tabs_picker = require("leetcode.picker.tabs")
local pick = require("fff")

return function(tabs)
    local tab_items = tabs_picker.items(tabs)

    local items = vim.tbl_map(function(item)
        return {
            entry = item.entry,
            text = tabs_picker.ordinal(item.value.question.q),
            value = item.value,
        }
    end, tab_items)

    local chosen = pick.pick({
        items = items,
        title = t("Select a Question"),
        width = tabs_picker.width,
        height = tabs_picker.height,
    })

    if chosen == nil then
        return log.warn("No selection")
    end

    tabs_picker.select(chosen.value)
end
