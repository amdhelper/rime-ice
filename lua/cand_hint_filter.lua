-- cand_hint_filter.lua — 候选提示滤镜（CyIME 对标 P0-2）
--   tone_hint  拼音标调：候选词每个字标带调拼音（单字默认读音）
--   gloss_hint 候选释义：中文词→英（CC-CEDICT 分桶 loaded on demand）/ 英文词→中（ECDICT 常用词）
--   两开关默认关（schema switches reset: 0），数据在 lua/ 下，按需只加载命中的桶。
--   铁律：已有 comment 的候选（错音提示/误触修正）不覆盖；加载失败静默跳过。
local M = {}

local tone_map = nil          -- [char] = "zhōng"
local buckets = {}            -- [filename] = table|false

local function find_file(name)
  local cands = {}
  pcall(function()
    local ok, d = pcall(function() return rime_api.get_user_data_dir() end)
    if ok and d then cands[#cands + 1] = d .. "/lua/" .. name end
    local ok2, d2 = pcall(function() return rime_api.get_shared_data_dir() end)
    if ok2 and d2 then cands[#cands + 1] = d2 .. "/lua/" .. name end
  end)
  for _, p in ipairs(cands) do
    local f = io.open(p, "r")
    if f then return f end
  end
  return nil
end

local function load_tsv(name)
  local f = find_file(name)
  if not f then return nil end
  local t = {}
  for line in f:lines() do
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local k, v = line:match("^([^\t]+)\t(.+)$")
      if k then t[k] = v end
    end
  end
  f:close()
  return t
end

local function bucket(name)
  local b = buckets[name]
  if b == nil then
    b = load_tsv(name) or false
    buckets[name] = b
  end
  return b or nil
end

local function is_cjk(cp)
  return cp ~= nil and cp >= 0x4E00 and cp <= 0x9FFF
end

-- 拼音标调：最多 8 个字，逐字查表，缺失则整条放弃（首次启用加载 ~70KB，~20ms）
local function tone_of(text)
  if not utf8 or not utf8.codes then return nil end
  if tone_map == nil then
    tone_map = load_tsv("tone_hint.tsv") or false
  end
  if not tone_map then return nil end
  local parts = {}
  local count = 0
  for _, cp in utf8.codes(text) do
    count = count + 1
    if count > 8 or not is_cjk(cp) then return nil end
    local py = tone_map[utf8.char(cp)]
    if not py then return nil end
    parts[#parts + 1] = py
  end
  if count == 0 then return nil end
  return table.concat(parts, " ")
end

-- 候选释义：中文按首字码位 %64 分桶，英文按首字母分桶 → 只加载一个小文件
local function gloss_of(text)
  if not utf8 or not utf8.codepoint then return nil end
  local cp = utf8.codepoint(text, 1)
  if is_cjk(cp) then
    local b = bucket(string.format("gloss_zh2en_%02d.tsv", cp % 64))
    return b and b[text] or nil
  end
  if text:match("^[A-Za-z][A-Za-z'%-%.]*$") then
    local b = bucket("gloss_en2zh_" .. text:sub(1, 1):lower() .. ".tsv")
    return b and b[text:lower()] or nil
  end
  return nil
end

function M.func(input, env)
  local ctx = env.engine.context
  local tone_on = ctx:get_option("tone_hint")
  local gloss_on = ctx:get_option("gloss_hint")
  if not (tone_on or gloss_on) then
    for cand in input:iter() do yield(cand) end
    return
  end
  for cand in input:iter() do
    local text = cand.text
    if text and text ~= "" then
      local ok, err = pcall(function()
        local real = cand:get_genuine()
        if real.comment and real.comment ~= "" then return end
        local hint = nil
        if tone_on then hint = tone_of(text) end
        if gloss_on then
          local g = gloss_of(text)
          if g then hint = hint and (hint .. " · " .. g) or g end
        end
        if hint then real.comment = hint end
      end)
      if not ok then log.warning("cand_hint_filter: " .. tostring(err)) end
    end
    yield(cand)
  end
end

return M
