-- Only the message reader needs this structure. Index each field once.
local function trim(s)
   return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parameters(s)
   local params = {}
   local pos = s:find(';', 1, true)
   while pos do
      local first, last, key = s:find('^;%s*([^%s=;]+)%s*=%s*', pos)
      if not first then error('invalid MIME parameter', 0) end
      pos = last + 1
      local value
      if s:sub(pos, pos) == '"' then
         last = pos
         repeat
            last = s:find('[\\"]', last + 1)
            if not last then error('unterminated MIME parameter', 0) end
            if s:sub(last, last) == '"' then break end
            last = last + 1 -- Skip a quoted-pair, including an escaped quote.
         until false
         value = s:sub(pos + 1, last - 1):gsub('\\(.)', '%1')
         pos = last + 1
      else
         last = s:find(';', pos, true) or (#s + 1)
         value = trim(s:sub(pos, last - 1))
         pos = last
      end
      params[key:lower()] = value
      pos = s:find(';', pos, true)
   end
   return params
end

local function readHeaders(data)
   local headers, pos = {}, 1
   while true do
      local eol = data:find("\n", pos, true)
      if not eol then error("missing MIME header separator", 0) end
      if eol == pos then return headers, eol + 1 end
      local line = data:sub(pos, eol - 1)
      local key, value = line:match("^([!-9;-~]+):(.*)$")
      if not key then error("invalid MIME header", 0) end
      key, pos = key:lower(), eol + 1
      if data:find("^[ \t]", pos) then
         local parts = { value }
         repeat
            eol = data:find("\n", pos, true)
            if not eol then error("incomplete folded header", 0) end
            parts[#parts + 1] = data:sub(pos, eol - 1)
            pos = eol + 1
         until not data:find("^[ \t]", pos)
         value = table.concat(parts)
      end
      if not headers[key] then
         local params
         if key == "content-type" or key == "content-disposition" then
            params = parameters(value)
            value = value:match("^[^;]*")
         end
         headers[key] = { value = trim(value), parameter = params }
      end
   end
end

local function decode(data, depth)
   depth = depth or 0
   if depth > 32 then error("excessive MIME nesting", 0) end
   local headers, start = readHeaders(data)
   local contentType = headers["content-type"]
   local kind = contentType and contentType.value:lower() or "text/plain"
   local message = { header = headers, type = kind }
   if kind:sub(1, 10) ~= "multipart/" then
      message.content = data:sub(start)
      return message
   end

   local boundary = contentType.parameter.boundary
   if not boundary or boundary == "" then error("missing MIME boundary", 0) end
   local marker, partStart = "--" .. boundary
   local parts = {}
   message.content = parts
   while start <= #data do
      local eol = data:find("\n", start, true) or (#data + 1)
      if data:sub(start, start + #marker - 1) == marker then
         local suffix = data:sub(start + #marker, eol - 1)
         local closing = suffix:match("^%-%-[ \t]*$")
         if closing or suffix:match("^[ \t]*$") then
            -- The LF immediately before a delimiter is part of the delimiter.
            if partStart then
               parts[#parts + 1] = decode(data:sub(partStart, start - 2), depth + 1)
            end
            if closing then return message end
            partStart = eol + 1
         end
      end
      start = eol + 1
   end
   error("incomplete MIME multipart", 0)
end

return decode
