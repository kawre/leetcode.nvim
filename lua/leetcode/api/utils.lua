local curl = require("plenary.curl")
local log = require("leetcode.logger")
local config = require("leetcode.config")
local headers = require("leetcode.api.headers")
local urls = require("leetcode.api.urls")

local uv = vim.uv or vim.loop

---@class lc.Api.Utils
local utils = {}

local IDEMPOTENT_METHODS = {
    get = true,
    head = true,
    options = true,
}

-- Retryable curl exit codes:
-- 7: Failed to connect to host
-- 28: Operation timeout
-- 35: SSL/TLS connect error
-- 52: Empty reply from server (idempotent methods only)
-- 56: Failure receiving network data (idempotent methods only)
local RETRYABLE_EXITS_IDEMPOTENT = {
    [7] = true,
    [28] = true,
    [35] = true,
    [52] = true,
    [56] = true,
}

-- For POST/PUT requests (e.g. submit/interpret/graphql), conservatively retry only
-- connection/handshake/timeout errors (exit 7/28/35) with at most 2 retries by default,
-- avoiding retries on 52/56 where the server may already have processed the payload.
local RETRYABLE_EXITS_MUTATING = {
    [7] = true,
    [28] = true,
    [35] = true,
}

local function truncate_text(str, max_len)
    if type(str) ~= "string" then
        return ""
    end
    local clean = vim.trim(str:gsub("%s+", " "))
    if #clean <= max_len then
        return clean
    end
    return clean:sub(1, max_len) .. "..."
end

local function has_raw_flag(raw, flags)
    for _, arg in ipairs(raw) do
        if type(arg) == "string" then
            for _, flag in ipairs(flags) do
                if arg == flag or vim.startswith(arg, flag .. "=") then
                    return true
                end
            end
        end
    end
    return false
end

local function merge_default_raw(raw, http_version)
    local merged = {}
    if type(raw) == "table" then
        for _, arg in ipairs(raw) do
            table.insert(merged, arg)
        end
    end

    if not has_raw_flag(merged, { "--connect-timeout" }) then
        table.insert(merged, "--connect-timeout")
        table.insert(merged, "5")
    end
    if not has_raw_flag(merged, { "--max-time", "-m" }) then
        table.insert(merged, "--max-time")
        table.insert(merged, "15")
    end
    if
        not http_version
        and not has_raw_flag(
            merged,
            { "--http1.1", "--http1.0", "--http2", "--http3", "--http0.9" }
        )
    then
        table.insert(merged, "--http1.1")
    end

    return merged
end

local function gen_dump_path()
    local id = string.gsub("xxxx4xxx", "[xy]", function(c)
        local v = (c == "x") and math.random(0, 0xf) or math.random(0, 0xb)
        return string.format("%x", v)
    end)
    local sep = package.config:sub(1, 1)
    local dir
    if sep == "\\" then
        dir = os.getenv("TEMP") or (uv.os_tmpdir and uv.os_tmpdir()) or "."
    else
        dir = os.getenv("XDG_RUNTIME_DIR") or (uv.os_tmpdir and uv.os_tmpdir()) or "/tmp"
    end
    return dir .. sep .. "plenary_curl_lc_" .. id .. ".headers"
end

local function cleanup_dump(path)
    if type(path) == "string" and path ~= "" then
        pcall(uv.fs_unlink, path)
    end
end

local function make_curl_err(exit_code, message, stderr)
    local detail = message
    if (type(detail) ~= "string" or detail == "") and type(stderr) == "string" and stderr ~= "" then
        detail = stderr
    end
    local msg = ("curl failed (exit %s)"):format(tostring(exit_code or "unknown"))
    if type(detail) == "string" and detail ~= "" then
        msg = msg .. ": " .. truncate_text(detail, 200)
    end
    return {
        code = exit_code or -1,
        exit = exit_code or -1,
        stderr = stderr,
        msg = msg,
    }
end

---@param endpoint string
function utils.put(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("put", options)
end

---@param endpoint string
function utils.post(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("post", options)
end

---@param endpoint string
---@param opts? table
function utils.get(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("get", options)
end

---@param query string
---@param variables? table optional
---@param opts? { callback?: function, endpoint?: string }
function utils.query(query, variables, opts)
    opts = vim.tbl_deep_extend("force", {
        body = {
            query = query,
            variables = variables,
        },
    }, opts or {})

    return utils.curl("post", opts)
end

---@private
---@param method string
---@param params table
function utils.curl(method, params)
    local params_cpy = vim.deepcopy(params or {})

    local method_lower = string.lower(method)
    local is_idempotent = IDEMPOTENT_METHODS[method_lower] == true
    local default_retry = is_idempotent and 3 or 2
    local retryable_exits = is_idempotent and RETRYABLE_EXITS_IDEMPOTENT
        or RETRYABLE_EXITS_MUTATING

    params = vim.tbl_deep_extend("force", {
        headers = headers.get(),
        compressed = false,
        retry = default_retry,
        timeout = 16000,
        endpoint = urls.base,
    }, params or {})

    params.raw = merge_default_raw(params.raw, params.http_version)

    local dump_path = nil
    if not params.dump then
        dump_path = gen_dump_path()
        params.dump = { "-D", dump_path }
    elseif type(params.dump) == "table" and type(params.dump[2]) == "string" then
        dump_path = params.dump[2]
    end

    local url = ("https://leetcode.%s%s"):format(config.domain, params.endpoint)

    if type(params.body) == "table" then
        params.body = vim.json.encode(params.body)
    end

    local tries = params.retry or 0
    local attempt = params._attempt or 1
    local base_delay = params.retry_delay or 500
    params._attempt = nil
    params.retry_delay = nil

    local function retry_delay()
        return math.min(base_delay * (2 ^ (attempt - 1)), 4000)
    end

    local function should_retry(err)
        if not err or tries <= 0 then
            return false
        end
        if err.status ~= nil and err.status >= 500 then
            return true
        end
        local exit_code = err.exit or err.code
        if exit_code ~= nil and exit_code ~= 0 and retryable_exits[exit_code] then
            return true
        end
        return false
    end

    if params.callback then
        local orig_cb = params.callback
        local settled = false

        local function safe_cb(res, err)
            if settled then
                return
            end
            settled = true
            vim.schedule(function()
                local ok, cb_err = pcall(orig_cb, res, err)
                if not ok then
                    log.error("API callback error: " .. tostring(cb_err))
                end
            end)
        end

        local function handle_outcome(out)
            local ok, res_or_err, err = pcall(utils.handle_res, out)
            local res
            if not ok then
                res = nil
                err = {
                    code = -1,
                    msg = "failed to handle response: " .. tostring(res_or_err),
                }
            else
                res = res_or_err
            end

            if should_retry(err) then
                local delay = retry_delay()
                log.debug(
                    ("retry %s %s (remaining=%d, delay=%dms)"):format(
                        method,
                        url,
                        tries - 1,
                        delay
                    )
                )
                params_cpy.retry = tries - 1
                params_cpy._attempt = attempt + 1
                vim.defer_fn(function()
                    local retry_ok, retry_err = pcall(utils.curl, method, params_cpy)
                    if not retry_ok then
                        safe_cb(nil, {
                            code = -1,
                            msg = "curl retry failed: " .. tostring(retry_err),
                        })
                    end
                end, delay)
            else
                safe_cb(res, err)
            end
        end

        params.callback = function(out, _)
            cleanup_dump(dump_path)
            vim.schedule(function()
                local ok, herr = pcall(handle_outcome, out)
                if not ok then
                    safe_cb(nil, {
                        code = -1,
                        msg = "unexpected callback error: " .. tostring(herr),
                    })
                end
            end)
        end

        params.on_error = function(err_info)
            cleanup_dump(dump_path)
            local out = {
                exit = type(err_info) == "table" and err_info.exit or -1,
                message = type(err_info) == "table" and err_info.message or tostring(err_info),
                stderr = type(err_info) == "table" and err_info.stderr or nil,
            }
            vim.schedule(function()
                local ok, herr = pcall(handle_outcome, out)
                if not ok then
                    safe_cb(nil, {
                        code = out.exit,
                        exit = out.exit,
                        msg = "unexpected curl error handler failure: " .. tostring(herr),
                    })
                end
            end)
        end

        local ok, start_err = pcall(curl[method], url, params)
        if not ok then
            cleanup_dump(dump_path)
            safe_cb(nil, {
                code = -1,
                msg = "failed to start curl: " .. tostring(start_err),
            })
        end
    else
        local sync_err_out = nil
        params.on_error = function(err_info)
            cleanup_dump(dump_path)
            sync_err_out = {
                exit = type(err_info) == "table" and err_info.exit or -1,
                message = type(err_info) == "table" and err_info.message or tostring(err_info),
                stderr = type(err_info) == "table" and err_info.stderr or nil,
            }
        end

        local ok, out = pcall(curl[method], url, params)
        cleanup_dump(dump_path)
        if not ok then
            out = {
                exit = -1,
                message = tostring(out),
            }
        elseif sync_err_out then
            out = sync_err_out
        end

        local res, err = utils.handle_res(out)

        if should_retry(err) then
            local delay = retry_delay()
            log.debug(
                ("retry %s %s (remaining=%d, delay=%dms)"):format(method, url, tries - 1, delay)
            )
            params_cpy.retry = tries - 1
            params_cpy._attempt = attempt + 1
            if not vim.in_fast_event() then
                vim.wait(delay, function()
                    return false
                end, 50)
            end
            return utils.curl(method, params_cpy)
        else
            return res, err
        end
    end
end

---@private
---@return table|nil, lc.err|nil
function utils.handle_res(out)
    local res, err
    log.debug(out)

    if type(out) ~= "table" then
        err = make_curl_err(-1, "invalid curl response")
    elseif out.exit ~= 0 then
        local exit_code = out.exit
        local msg = out.message
        if exit_code == nil then
            exit_code = 28
            msg = msg or "curl request timed out"
        end
        err = make_curl_err(exit_code, msg, out.stderr)
    elseif type(out.status) ~= "number" or out.status < 200 or out.status >= 300 then
        local snippet = truncate_text(out.body, 200)
        res = out.body
        err = {
            code = 0,
            status = out.status,
            response = out,
            msg = "http error "
                .. tostring(out.status)
                .. (snippet ~= "" and ("\n\n" .. snippet) or ""),
            out = out.body,
        }
    elseif type(out.body) ~= "string" or vim.trim(out.body) == "" then
        res = nil
        err = {
            code = 0,
            status = out.status,
            response = out,
            msg = ("empty response body (HTTP %d)"):format(out.status),
            out = out.body,
        }
    else
        local decoded, decode_err = utils.decode(out.body)
        if decode_err then
            local snippet = truncate_text(out.body, 200)
            res = nil
            err = {
                code = 0,
                status = out.status,
                response = out,
                out = out.body,
                decode_err = decode_err,
                msg = ("invalid JSON response (HTTP %d): %s"):format(
                    out.status,
                    snippet ~= "" and snippet or decode_err
                ),
            }
        else
            res = decoded
        end
    end

    return res, utils.check_err(err)
end

---@param err lc.err
function utils.check_err(err)
    if not err then
        return
    end

    if err.status then
        if err.status == 401 or err.status == 403 then
            -- require("leetcode.command").expire()
            err.msg =
                "Your cookie may have expired, or LeetCode has temporarily restricted API access"
        end
    end

    return err
end

function utils.decode(str)
    if type(str) ~= "string" or vim.trim(str) == "" then
        return nil, "empty json input"
    end
    local ok, res = pcall(vim.json.decode, str)
    if not ok then
        return nil, tostring(res)
    end
    return res, nil
end

function utils.normalize_similar_cn(s)
    s = select(2, pcall(utils.decode, s))
    if type(s) ~= "table" then
        return {}
    end

    return vim.tbl_map(function(sq)
        return {
            title = sq.title,
            translated_title = sq.translatedTitle,
            paid_only = sq.isPaidOnly,
            title_slug = sq.titleSlug,
            difficulty = sq.difficulty,
        }
    end, s)
end

function utils.lvl_to_name(lvl)
    return ({ "Easy", "Medium", "Hard" })[lvl]
end

---@return lc.cache.Question[]
function utils.normalize_problems(problems)
    problems = vim.tbl_filter(function(p)
        return not p.stat.question__hide
    end, problems)

    local comp = function(a, b)
        local a_fid = a.stat.frontend_question_id
        local b_fid = b.stat.frontend_question_id

        local is_num_a = tonumber(a_fid)
        local is_num_b = tonumber(b_fid)

        if is_num_a and is_num_b then
            return tonumber(a_fid) < tonumber(b_fid)
        elseif is_num_a then
            return true
        elseif is_num_b then
            return false
        else
            return a_fid < b_fid
        end
    end
    table.sort(problems, comp)

    return vim.tbl_map(function(p)
        return {
            status = p.status == vim.NIL and "todo" or p.status, -- api returns nil for todo
            id = p.stat.question_id,
            frontend_id = p.stat.frontend_question_id,
            title = p.stat.question__title,
            title_cn = "",
            title_slug = p.stat.question__title_slug,
            link = ("https://leetcode.%s/problems/%s/"):format(
                config.domain,
                p.stat.question__title_slug
            ),
            paid_only = p.paid_only,
            ac_rate = p.stat.total_acs * 100 / math.max(p.stat.total_submitted, 1),
            difficulty = utils.lvl_to_name(p.difficulty.level),
            starred = p.is_favor,
            topic_tags = {},
        }
    end, problems)
end

---@param problems lc.cache.Question[]
---@param titles { questionId: integer, title: string }[]
function utils.translate_titles(problems, titles)
    local map = {}
    for _, title in ipairs(titles) do
        map[title.questionId] = title.title
    end

    return vim.tbl_map(function(p)
        local title = map[tostring(p.id)]
        if title then
            p.title_cn = title
        end
        return p
    end, problems)
end

return utils
