local log = require("leetcode.logger")
local urls = require("leetcode.api.urls")

local config = require("leetcode.config")
local utils = require("leetcode.api.utils")

local t = require("leetcode.translator")
local uv = vim.uv or vim.loop

---@class lc.Interpreter
local interpreter = {}

interpreter.poll_config = {
    initial_delay_ms = 600,
    max_attempts = 45,
    max_duration_ms = 60000,
    max_consecutive_errors = 3,
    premium_intervals = { 600, 900, 1200 },
    default_intervals = { 800, 1200, 1500 },
}

---@param item lc.interpreter_response
---
---@return lc.interpreter_response
function interpreter:handle_item(item)
    local success = false
    if item.status_code == 10 then
        success = type(item.compare_result) == "string"
                and item.compare_result:match("^[1]+$") ~= nil
            or false
        item.status_msg = success and "Accepted" or "Wrong Answer"
    end

    local submission = false
    if item.submission_id ~= nil then
        submission = not tostring(item.submission_id):find("runcode") and true or false
    end
    local hl = success and "leetcode_ok" or "leetcode_error"

    if item.status_code == 15 and item.invalid_testcase then
        item.status_msg = "Invalid Testcase"
    end

    item._ = {
        title = " " .. t(item.status_msg or "Unknown"),
        hl = hl,
        success = success,
        submission = submission,
    }

    return item
end

local function is_cancelled(opts)
    return type(opts) == "table" and type(opts.is_cancelled) == "function" and opts.is_cancelled()
end

local function next_poll_interval(cfg, state, attempts)
    local is_premium = config.auth and config.auth.is_premium
    local intervals = is_premium and cfg.premium_intervals or cfg.default_intervals
    if attempts >= 10 then
        return intervals[3] or intervals[#intervals]
    elseif state == "STARTED" then
        return intervals[2] or intervals[1]
    else
        return intervals[1]
    end
end

---@param id string
---@param callback function
---@param opts? table
function interpreter.listener(id, callback, opts)
    if not id or tostring(id) == "" then
        callback(nil, nil, { msg = "Missing judge submission id" })
        return
    end

    local cfg = vim.tbl_deep_extend("force", {}, interpreter.poll_config, opts or {})
    local start_ms = uv.now()
    local attempts = 0
    local consecutive_errors = 0

    local function has_timed_out()
        return attempts >= cfg.max_attempts or (uv.now() - start_ms) >= cfg.max_duration_ms
    end

    local function timeout_err()
        local elapsed_s = math.floor((uv.now() - start_ms) / 1000)
        return {
            msg = ("Judge polling timed out after %d attempts (%ds)"):format(attempts, elapsed_s),
        }
    end

    local function listen()
        if is_cancelled(opts) then
            return
        end

        if has_timed_out() then
            callback(nil, nil, timeout_err())
            return
        end

        attempts = attempts + 1

        interpreter.check(id, function(item, err)
            if is_cancelled(opts) then
                return
            end

            if err then
                -- Do not keep polling when authentication/access is explicitly rejected.
                if err.status == 401 or err.status == 403 then
                    callback(nil, nil, err)
                    return
                end

                consecutive_errors = consecutive_errors + 1
                if consecutive_errors >= cfg.max_consecutive_errors then
                    callback(nil, nil, err)
                    return
                end

                if has_timed_out() then
                    callback(nil, nil, timeout_err())
                    return
                end

                local retry_interval = next_poll_interval(cfg, "STARTED", attempts)
                log.debug(
                    ("judge check transient error (%d/%d): %s"):format(
                        consecutive_errors,
                        cfg.max_consecutive_errors,
                        tostring(err.msg or err)
                    )
                )
                vim.defer_fn(listen, retry_interval)
                return
            end

            if type(item) ~= "table" then
                consecutive_errors = consecutive_errors + 1
                local invalid_err = { msg = "Invalid judge status response" }
                if consecutive_errors >= cfg.max_consecutive_errors then
                    callback(nil, nil, invalid_err)
                    return
                end
                if has_timed_out() then
                    callback(nil, nil, timeout_err())
                    return
                end
                vim.defer_fn(listen, next_poll_interval(cfg, "STARTED", attempts))
                return
            end

            consecutive_errors = 0

            if item.status_code then -- got results
                local ok, handled = pcall(interpreter.handle_item, interpreter, item)
                if not ok then
                    callback(nil, nil, {
                        msg = "Failed to handle judge result: " .. tostring(handled),
                    })
                    return
                end
                callback(handled)
            else -- still judging
                local state_ok, state_err = pcall(callback, nil, item.state)
                if not state_ok then
                    callback(nil, nil, {
                        msg = "Failed to update judge state: " .. tostring(state_err),
                    })
                    return
                end

                if has_timed_out() then
                    callback(nil, nil, timeout_err())
                    return
                end

                local interval = next_poll_interval(cfg, item.state, attempts)
                vim.defer_fn(listen, interval)
            end
        end)
    end

    vim.defer_fn(listen, cfg.initial_delay_ms)
end

---@class lc.Interpret.body
---@field question lc.question_res
---@field typed_code string
---@field data_input string

---@param submit boolean
---@param q lc.ui.Question
---@param body lc.Interpret.body|string
---@param callback function
---@param opts? table
function interpreter.run(submit, q, body, callback, opts)
    local url = (submit and urls.submit or urls.interpret):format(q.q.title_slug)

    interpreter.fetch(url, {
        body = body,
        callback = function(res, err)
            if is_cancelled(opts) then
                return
            end

            if err then
                if err.status == 429 then
                    err.msg = "You have attempted to run code too soon"
                    err.lvl = vim.log.levels.WARN
                end
                callback(nil, nil, err)
                return
            end

            if type(res) ~= "table" then
                callback(nil, nil, { msg = "Invalid response from judge endpoint" })
                return
            end

            local id = submit and res.submission_id or res.interpret_id
            if not id or tostring(id) == "" then
                local msg = res.error
                    or ("Missing %s in judge response"):format(
                        submit and "submission_id" or "interpret_id"
                    )
                callback(nil, nil, { msg = tostring(msg) })
                return
            end

            local prep_ok, prep_err = pcall(function()
                q.console.testcase:snapshot(id, res)
                q.console.result:clear()
            end)
            if not prep_ok then
                callback(nil, nil, {
                    msg = "Failed to prepare judge console: " .. tostring(prep_err),
                })
                return
            end

            interpreter.listener(id, callback, opts)
        end,
    })
end

---@param id string
---@param cb function
---
---@return lc.Interpreter.Response
function interpreter.check(id, cb)
    local url = urls.check:format(id)
    utils.get(url, { callback = cb })
end

function interpreter.fetch(url, opts)
    utils.post(url, {
        body = opts.body,
        callback = opts.callback,
    })
end

return interpreter
