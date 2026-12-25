-- block_candidates_filter.lua — 屏蔽候选（CyIME 对标 P1-5）
--
-- 用户在候选栏长按「屏蔽该词」（安卓 App「已屏蔽候选」页可恢复；桌面用 rimi-block
-- 命令增删）后，把词条文本写进用户目录 blocked_candidates.txt，每行一个词（# 开头为注释）。
--
-- 本滤镜在引擎候选流里整条丢掉命中的候选：候选下标/翻页/展开候选窗/数字选择都仍然
-- 对齐 Rime 引擎自己的菜单（不是 UI 层事后过滤，不会出现「点了 A 上屏 B」）。
--
-- 开关 block_candidates（默认开，schema switches reset: 1）。文件不存在或读不到 → 直通。
-- 每次调用重读文件：屏蔽/恢复后只要刷新候选即可生效，不用重启 fcitx5 / 重新部署。

local M = {}

local function find_block_file()
  local dirs = {}
  pcall(function()
    local d = rime_api.get_user_data_dir()
    if d and d ~= "" then dirs[#dirs + 1] = d end
  end)
  pcall(function()
    local d = rime_api.get_shared_data_dir()
    if d and d ~= "" then dirs[#dirs + 1] = d end
  end)
  for _, d in ipairs(dirs) do
    local f = io.open(d .. "/blocked_candidates.txt", "r")
    if f then return f end
  end
  return nil
end

local function load_blocked()
  local set = {}
  local f = find_block_file()
  if not f then return set, 0 end
  local n = 0
  for line in f:lines() do
    local w = line:match("^%s*(.-)%s*$")
    -- 去掉可能混入的 UTF-8 BOM
    if w:sub(1, 3) == "\239\187\191" then w = w:sub(4) end
    if w ~= "" and w:sub(1, 1) ~= "#" then
      set[w] = true
      n = n + 1
    end
  end
  f:close()
  return set, n
end

function M.func(input, env)
  local ctx = env.engine.context
  if not ctx:get_option("block_candidates") then
    for cand in input:iter() do yield(cand) end
    return
  end
  local blocked, n = load_blocked()
  if n == 0 then
    for cand in input:iter() do yield(cand) end
    return
  end
  for cand in input:iter() do
    local text = cand.text
    if not (text and blocked[text]) then yield(cand) end
  end
end

return M
