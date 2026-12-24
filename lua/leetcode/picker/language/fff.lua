local log = require("leetcode.logger")
local t = require("leetcode.translator")
local langage_picker = require("leetcode.picker.language")
local pick = require("fff")

---@param question lc.ui.Question
return function(question, cb)
    local language_items = langage_picker.items(question.q.code_snippets)

    local items = {}
    for _, item in ipairs(language_items) do
        if item then
            table.insert(items, {
                entry = item.entry,
                text = langage_picker.ordinal(item.value),
                value = item.value,
            })
        end
    end

    local chosen = pick.pick({
        items = items,
        title = t("Available Languages"),
        width = langage_picker.width,
        height = langage_picker.height,
    })

    if chosen == nil then
        return log.warn("No selection")
    end

    langage_picker.select(chosen.value.t, question, cb)
end
