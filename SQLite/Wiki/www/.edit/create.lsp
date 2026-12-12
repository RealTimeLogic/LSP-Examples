<?lsp

local wikidata=request:method() == "POST" and request:data"data"
if wikidata then
   local su=require"sqlutil"
   local env,conn=su.open"wiki"
   local sql=string.format("INSERT INTO wiki (relpath,data) VALUES(%s,%s)",
                           luasql.quotestr(relpath), -- relpath set by wikifunc
                           luasql.quotestr(wikidata))
   local ok,err=conn:execute(sql)
   su.close(env,conn)
   if ok then
      response:sendredirect(request:url())
   end
   response:senderror(500,err)
   return
end

?>
<html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Create Wiki Page</title>
    <link rel="stylesheet" href="<?lsp=app.dir:baseuri()?>style.css">
  </head>
  <body>
    <main>
      <h1>Create New Wiki Page</h1>
      <form method="post">
        <label for="data">Page text</label><br>
        <textarea id="data" name="data"></textarea>
        <input type="submit" value="Save page" />
      </form>
    </main>
  </body>
</html>
