--- The text of the UI in Chinese, as leetcode.cn words it.
---@type leet.i18n.text
local M = {}

local GREETINGS =
	{ morning = "早上好", afternoon = "下午好", evening = "晚上好", night = "夜深了" }
local UNITS = { w = "周", d = "天", h = "小时", m = "分钟" }
local SKILLS = { fundamental = "基础", intermediate = "进阶", advanced = "高级" }
local DIFFICULTIES = { All = "全部", Easy = "简单", Medium = "中等", Hard = "困难" }
local STATUSES = { ac = "已解答", notac = "尝试过", todo = "未解答" }

-- Pages and the launcher
M.account = "账户"
M.menu = "菜单"
M.problems = "题库"
M.statistics = "统计"
M.loading = "加载中"
M.signing_in = "登录中"
M.continue = "继续"
M.daily_challenge = "每日一题"
M.quit = "退出"
M.back = "返回"

-- The dashboard
M.not_signed_in = "未登录"
M.continue_detail = "打开上次做的题目"
M.daily_detail = "打开今天的题目"
M.problems_tile = "浏览、刷新"
M.problems_detail = "全部题目、刷新列表和更多最近记录"
M.random_tile = "随机来一题"
M.random_detail = "随机打开一道题"
M.statistics_tile = "技能、热力图"
M.statistics_detail = "技能、语言和一年的提交"
M.account_tile = "Cookie、退出"
M.account_detail = "会话 Cookie 与退出登录"
M.open_recent_detail = "再次打开"
M.open_hint = "打开"
M.quit_hint = "退出"
M.daily_tile = "今天的题目"
M.browse_tile = "搜索、筛选"
M.refresh_tile = "重新获取列表"
M.daily = "每日"
M.signed_in_as = "已登录"
M.cookie_tile = "粘贴新的"
M.sign_out_tile = "忘记会话"
M.cookie_detail = "粘贴新的会话 Cookie"
M.sign_out_detail = "忘记此会话并退出"
M.sign_in_card = "登录 LeetCode"
M.sign_in_local = "它只保存在本机。"
M.sign_in = "登录"
M.sign_in_desc = "粘贴你的会话 Cookie"
M.sign_in_step_browser = "在浏览器中登录 LeetCode"
M.sign_in_step_copy = "复制发往 LeetCode 的请求的 Cookie"
M.sign_in_step_copy_hint = "开发者工具 › 网络 › 任意请求 › 标头 › Cookie"
M.sign_in_step_paste = "粘贴到这里"
M.sign_in_submit = "↵ 登录"
M.sign_in_paste = "从剪贴板粘贴"

---@param name string
function M.sign_in_missing(name)
	return ("Cookie 中缺少 %s"):format(name)
end
M.cookie = "Cookie"
M.sign_out = "退出登录"

function M.greeting(part, name)
	return ("%s，%s"):format(GREETINGS[part] or "你好", name)
end

function M.accepted_rate(rate)
	return ("通过率 %.1f%%"):format(rate)
end

M.date_format = "%-m月%-d日"

M.just_now = "刚刚"

function M.ago(count, unit)
	return ("%d %s前"):format(count, UNITS[unit] or unit)
end

-- The problems page
M.browse = "浏览"
M.browse_desc = "搜索并筛选所有题目"
M.random = "随机一题"
M.refresh = "刷新"
M.refresh_desc = "重新获取题目列表"
M.recent = "最近"
M.open = "打开"
M.recent_empty = "你做过的题目会显示在这里"

-- Statistics
M.update = "更新"
M.updating = "更新中"
M.updated = "已更新"
M.nothing_yet = "暂无数据"
M.languages = "语言"
M.solved_count = "已解答"
-- After a number each, as "123 次提交".
M.submissions = "次提交"
M.active_days = "天有提交"
M.best_streak = "天最长连续"
M.less = "少"
M.more = "多"

function M.skill(skill)
	return SKILLS[skill] or skill
end

function M.month(month)
	return ("%d月"):format(month)
end

-- Problems and their state
function M.difficulty(difficulty)
	local name = difficulty:sub(1, 1):upper() .. difficulty:sub(2):lower()
	return DIFFICULTIES[name] or difficulty
end

function M.status(status)
	return STATUSES[status] or STATUSES.todo
end

-- The browser
M.search_problems = "搜索题目"
M.to_search = "搜索"
M.no_matches = "没有符合筛选条件的题目"
M.any = "全部"
M.todo = "未开始"
M.free = "免费"
M.column_title = "题目"
M.column_acceptance = "通过率"
M.hint_open = "打开"
M.hint_search = "搜索"
M.hint_random = "随机"
M.hint_filters = "筛选"
M.hint_close = "关闭"

function M.of_total(total)
	return (" / %d"):format(total)
end

-- The description
M.premium = "会员"
M.hints = "提示"
M.topics = "相关标签"
M.similar_questions = "相似题目"
M.no_hints = "暂无提示"

function M.acceptance(rate, total)
	return ("通过率 %s，共 %s 次提交"):format(rate, total)
end

-- The console
M.tab_testcase = "测试用例"
M.tab_result = "测试结果"
M.add = "添加"
M.remove = "删除"
M.reset = "重置"
M.edit = "编辑"
M.switch = "切换"
M.results_empty = "运行代码，看看结果如何。"
M.results_how = "%s 运行测试用例，%s 提交判题"

function M.case(index)
	return ("用例 %d"):format(index)
end

-- The judge at work
M.step_queued = "排队中"
M.step_judging = "判题中"
M.step_result = "结果"
M.judging_submit = "正在提交你的代码"
M.judging_run = "正在运行测试用例"

-- Results
M.runtime = "执行用时"
M.memory = "消耗内存"
M.beats = "击败"
M.input = "输入"
M.output = "输出"
M.expected = "预期结果"
M.use_testcase = "添加到测试用例"
M.last_input = "最后执行的输入"
M.stdout = "标准输出"
M.fullscreen = "全屏"
M.show_all = "显示全部"
M.close = "关闭"
M.judge_failed = "判题出错，不是你的代码有问题。请再运行一次。"
M.too_soon = "过于频繁"
M.run_failed = "运行失败"
M.runner_busy = "正在运行中，请稍候"
M.something_went_wrong = "出错了"
M.too_soon_hint = "LeetCode 每隔几秒才接受一次运行。请稍等片刻，再 %s。"

function M.passed(correct, total)
	return ("通过 %d/%d"):format(correct, total)
end

function M.lines(count)
	return ("%d 行"):format(count)
end

function M.more_lines(count)
	return ("… 还有 %d 行"):format(count)
end

function M.invalid_case(index)
	return ("用例 %d 不是此题的有效输入。"):format(index)
end

function M.edit_case(index)
	return ("编辑用例 %d"):format(index)
end

function M.opening(title)
	return ("正在打开 %s"):format(title)
end
M.opening_daily = "正在打开每日一题"
M.drawing_random = "正在随机挑选题目"

-- 每个按键的作用，用于窗口按 `?` 时显示的按键列表
M.key_open = "打开光标所在项"
M.key_back = "返回菜单"
M.key_quit = "退出 leetcode.nvim"
M.key_update = "更新统计"
M.key_open_link = "打开光标下的链接"
M.key_close = "关闭"
M.key_case_add = "添加测试用例"
M.key_case_remove = "删除此测试用例"
M.key_case_reset = "重置测试用例"
M.key_case_edit = "在字段中输入"
M.key_next_tab = "下一个标签"
M.key_prev_tab = "上一个标签"
M.key_use_testcase = "将此输入作为测试用例运行"
M.key_full_output = "显示全部输出"
M.key_go_to_case = "跳到失败的测试用例"
M.key_sign_in_type = "输入 Cookie"
M.key_sign_in_paste = "用剪贴板中的 Cookie 登录"
M.key_sign_in_open = "在浏览器中打开 LeetCode 登录页"

---@param n integer
function M.key_case(n)
	return ("测试用例 %d"):format(n)
end

return M
