<?lsp
local function escapeHtml(text)
   return (text:gsub("[&<>]", {["&"]="&amp;", ["<"]="&lt;", [">"]="&gt;"}))
end

local function emitForm() ?>
<div id="form">
<form method="post">
  <label for="msg">Enter new message</label><br>
  <textarea id="msg" name="msg"></textarea>
  <br/><input type="submit"/>
</form>
</div>
<?lsp end ?>

<!DOCTYPE html>
<html lang="en">
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
<meta charset="utf-8" />
<title>SQLite and Lua Tutorial</title>
<link rel="stylesheet" href="style.css" />
</head>
<body>
<?lsp
  local su=require"sqlutil"
  local data=request:data()
  if request:method() == "POST" and data.msg then
     -- Quote and prevent SQL injection by escaping '
     local msg=luasql.quotestr(data.msg)
     local sql=string.format("INSERT INTO messages (msg) values(%s)",msg)
     local env,conn = su.open"file"
     local ok,err = conn:execute(sql) -- Insert msg into database
     su.close(env,conn)
     msg = err and ("Operation failed: "..escapeHtml(err)) or "Message inserted"
     response:write("<p>",msg,"</p>")
     response:write([[<p><a href="index.lsp">Continue</a></p>]])
  else
     local function execute(cur)
        local key,msg = cur:fetch()
        while key do
           response:write('<div><h3>Message ',key,'</h3>',escapeHtml(msg or ""),'</div>')
           key,msg = cur:fetch()
        end
        return true
     end
     local function opendb() return su.open"file" end
     response:write"<div class='messages'>"
     local ok,err=su.select(opendb,"key,msg FROM messages", execute)
     if not ok then response:write("DB err: "..escapeHtml(err)) end
     response:write"</div>"
     emitForm()
  end
?>
</body>
</html>
 
