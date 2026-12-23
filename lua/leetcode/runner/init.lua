---@module 'plenary'

local log = require("leetcode.logger")
local interpreter = require("leetcode.api.interpreter")
local config = require("leetcode.config")
local Judge = require("leetcode.logger.spinner.judge")

local uv = vim.uv or vim.loop

---@type Path
local leetbody = config.storage.cache:joinpath("body")
leetbody:touch()

---@class lc.Runner
---@field question lc.ui.Question
---@field _judge? lc.Judge
---@field _watchdog? uv.uv_timer_t
---@field _cancelled? boolean
local Runner = {}
Runner.__index = Runner

Runner.running = false
Runner.watchdog_timeout_ms = 90000

local function close_timer(timer)
    if not timer then
        return
    end
    pcall(function()
        if not timer:is_closing() then
            timer:stop()
            timer:close()
        end
    end)
end

---@param self lc.Runner
---@param submit boolean
Runner.run = vim.schedule_wrap(function(self, submit)
    if Runner.running then
        return log.warn("Runner is busy")
    end

    local ok, err = pcall(Runner.handle, self, submit)
    if not ok then
        self:stop(tostring(err))
        log.error(err)
    end
end)

---@param err_msg? string
function Runner:stop(err_msg)
    Runner.running = false

    if type(self) ~= "table" then
        return
    end

    self._cancelled = true

    if self._watchdog then
        close_timer(self._watchdog)
        self._watchdog = nil
    end

    local judge = self._judge
    self._judge = nil
    if judge and not judge._closed then
        pcall(function()
            if err_msg then
                judge:error(err_msg)
            else
                judge:stop()
            end
        end)
    end
end

function Runner:handle(submit)
    Runner.running = true
    self._cancelled = false
    local question = self.question

    local body = {
        lang = question.lang,
        typed_code = self.question:editor_submit_lines(submit),
        question_id = question.q.id,
        data_input = not submit and question.console.testcase:content(),
    }

    local judge = Judge:init()
    self._judge = judge

    local watchdog = uv.new_timer()
    self._watchdog = watchdog
    watchdog:start(
        Runner.watchdog_timeout_ms,
        0,
        vim.schedule_wrap(function()
            if self._watchdog ~= watchdog or self._cancelled then
                return
            end
            local msg = "Runner timed out waiting for judge response"
            self:stop(msg)
            log.error(msg)
        end)
    )

    local function callback(item, state, err)
        if self._cancelled then
            return
        end

        if err or item then
            self._cancelled = true
            Runner.running = false
            if self._watchdog then
                close_timer(self._watchdog)
                self._watchdog = nil
            end
            self._judge = nil
        end

        local ok, cb_err = pcall(function()
            if item then
                local meta = type(item) == "table" and item._ or nil
                local status_msg = type(item) == "table" and item.status_msg or "Finished"
                if meta and meta.success then
                    judge:success(status_msg)
                else
                    judge:error(status_msg)
                end
            elseif state then
                judge:from_state(state)
            elseif err then
                local msg = type(err) == "table" and err.msg or tostring(err)
                judge:error(msg or "Something went wrong")
            end

            if item then
                question.console.result:handle(item)
            end
        end)

        if not ok then
            if not judge._closed then
                pcall(judge.error, judge, "Failed to render judge result")
            end
            self:stop()
            log.error("Runner callback error: " .. tostring(cb_err))
        end
    end

    leetbody:write(vim.json.encode(body), "w")
    interpreter.run(submit, question, leetbody:absolute(), callback, {
        is_cancelled = function()
            return self._cancelled == true
        end,
    })
end

---@param question lc.ui.Question
function Runner:init(question)
    return setmetatable({ question = question }, self)
end

return Runner
