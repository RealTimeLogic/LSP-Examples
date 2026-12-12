<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Wiki Index</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
<main>

<h1>Wiki Index</h1>
<?lsp

local pages=0 -- Pages in Wiki

-- sqlutil select callback. Emit all wiki entries as html links.
local function emitlinks(cur)
   local relpath,data = cur:fetch()
   while relpath do
      local href=relpath:gsub("[^/]+", ba.urlencode) -- Encode each page name, keeping path separators.
      response:write('<a href="./',app.escapeHtml(href),'">',app.escapeHtml(relpath),'</a><br>')
      relpath,data = cur:fetch()
      pages = pages +1
   end
end
local su=require"sqlutil"
-- Execute SQL: SELECT relpath,data FROM wiki
su.select(function() return su.open"wiki" end,"relpath,data FROM wiki",emitlinks)

if pages==0 then
   response:write"<p>You do not have any pages. <a href='my-first-wiki-page'>Create a page</a>.</p>"
end

?>

</main>
</body>
</html>
