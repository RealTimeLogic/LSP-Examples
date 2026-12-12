<?lsp
response:setheader("Vary", "HX-Request")
local fullPage = request:header("HX-Request") ~= "true"
local users = {
  { name = "Alice", email = "alice@example.com" },
  { name = "Bob", email = "bob@example.com" },
  { name = "Carol", email = "carol@example.com" }
}
?>

<?lsp if fullPage then ?>
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>User Directory</title>
  <link rel="stylesheet" href="style.css">
</head>
<body><main><h1>User Directory</h1>
<?lsp end ?>
<ul>
<?lsp for _, user in ipairs(users) do ?>
  <li>
    <strong><?lsp= user.name ?></strong> - <?lsp= user.email ?>
  </li>
<?lsp end ?>
</ul>
<?lsp if fullPage then ?>
<p><a href="./">Back</a></p></main></body></html>
<?lsp end ?>
