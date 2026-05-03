-- Minimal JSON encode/decode for Driftly responses.
local JSON = {}

-- ── Decoder ──────────────────────────────────────────────────────────────────

local function decode(str)
  local pos = 1

  local function skip()
    while pos <= #str and str:sub(pos, pos):match('%s') do pos = pos + 1 end
  end

  local parseValue -- forward declaration

  local function parseString()
    pos = pos + 1 -- skip opening "
    local buf = {}
    local escapes = {
      ['"'] = '"', ['\\'] = '\\', ['/'] = '/',
      n = '\n', r = '\r', t = '\t', b = '\b', f = '\f',
    }
    while pos <= #str do
      local ch = str:sub(pos, pos)
      if ch == '"' then
        pos = pos + 1
        return table.concat(buf)
      elseif ch == '\\' then
        pos = pos + 1
        local esc = str:sub(pos, pos)
        if esc == 'u' then
          -- 4-hex unicode: keep as-is (ASCII range covers our use case)
          local hex = str:sub(pos + 1, pos + 4)
          local cp = tonumber(hex, 16) or 63
          if cp < 128 then
            table.insert(buf, string.char(cp))
          else
            table.insert(buf, '?')
          end
          pos = pos + 5
        else
          table.insert(buf, escapes[esc] or esc)
          pos = pos + 1
        end
      else
        table.insert(buf, ch)
        pos = pos + 1
      end
    end
    error('Unterminated string')
  end

  local function parseArray()
    pos = pos + 1 -- skip [
    local arr = {}
    skip()
    if str:sub(pos, pos) == ']' then pos = pos + 1; return arr end
    while true do
      table.insert(arr, parseValue())
      skip()
      local ch = str:sub(pos, pos)
      if     ch == ']' then pos = pos + 1; return arr
      elseif ch == ',' then pos = pos + 1
      else   error('Expected , or ] in array at ' .. pos)
      end
    end
  end

  local function parseObject()
    pos = pos + 1 -- skip {
    local obj = {}
    skip()
    if str:sub(pos, pos) == '}' then pos = pos + 1; return obj end
    while true do
      skip()
      if str:sub(pos, pos) ~= '"' then error('Expected string key at ' .. pos) end
      local key = parseString()
      skip()
      if str:sub(pos, pos) ~= ':' then error('Expected : at ' .. pos) end
      pos = pos + 1
      obj[key] = parseValue()
      skip()
      local ch = str:sub(pos, pos)
      if     ch == '}' then pos = pos + 1; return obj
      elseif ch == ',' then pos = pos + 1
      else   error('Expected , or } in object at ' .. pos)
      end
    end
  end

  parseValue = function()
    skip()
    local ch = str:sub(pos, pos)
    if ch == '"' then
      return parseString()
    elseif ch == '{' then
      return parseObject()
    elseif ch == '[' then
      return parseArray()
    elseif str:sub(pos, pos + 3) == 'true' then
      pos = pos + 4; return true
    elseif str:sub(pos, pos + 4) == 'false' then
      pos = pos + 5; return false
    elseif str:sub(pos, pos + 3) == 'null' then
      pos = pos + 4; return nil
    else
      local numStr = str:match('^-?%d+%.?%d*[eE]?[+-]?%d*', pos)
      if numStr then
        pos = pos + #numStr
        return tonumber(numStr)
      end
      error('Unexpected token at position ' .. pos .. ': ' .. str:sub(pos, pos + 10))
    end
  end

  return parseValue()
end

function JSON.decode(str)
  if not str or str == '' then return nil, 'empty input' end
  local ok, result = pcall(decode, str)
  if ok then return result end
  return nil, result
end

-- ── Encoder ──────────────────────────────────────────────────────────────────

local function encodeValue(v, seen)
  local t = type(v)
  if t == 'string' then
    return '"'
      .. v:gsub('\\', '\\\\')
          :gsub('"',  '\\"')
          :gsub('\n', '\\n')
          :gsub('\r', '\\r')
          :gsub('\t', '\\t')
      .. '"'
  elseif t == 'number' then
    if v ~= v then return 'null' end -- NaN guard
    return v == math.floor(v) and string.format('%d', v) or string.format('%.8g', v)
  elseif t == 'boolean' then
    return v and 'true' or 'false'
  elseif t == 'nil' then
    return 'null'
  elseif t == 'table' then
    if seen[v] then return 'null' end
    seen[v] = true
    -- Detect array: consecutive integer keys starting at 1
    local isArray = (#v > 0)
    if isArray then
      for k in pairs(v) do
        if type(k) ~= 'number' or k < 1 or k ~= math.floor(k) or k > #v then
          isArray = false; break
        end
      end
    end
    local parts = {}
    if isArray then
      for _, item in ipairs(v) do
        table.insert(parts, encodeValue(item, seen))
      end
      seen[v] = nil
      return '[' .. table.concat(parts, ',') .. ']'
    else
      for k, val in pairs(v) do
        if type(k) == 'string' or type(k) == 'number' then
          table.insert(parts, '"' .. tostring(k) .. '":' .. encodeValue(val, seen))
        end
      end
      seen[v] = nil
      return '{' .. table.concat(parts, ',') .. '}'
    end
  end
  return 'null'
end

function JSON.encode(v)
  return encodeValue(v, {})
end

return JSON
