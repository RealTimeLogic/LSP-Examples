<!DOCTYPE html>
<html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
     <link rel='shortcut icon' type='image/x-icon' href='/public/favicon.ico' />
    <link type="text/css" href="/public/style.css" rel="Stylesheet" />
  </head>
<body>
  <div id="logo">
    <img src="/public/BarracudaServer.png" />
  </div>
  <form id="login" method="post">
    <div class="rtltmb">Login</div>
    <div class="marg">
      <table>
        <tr>
          <th><label for="name">Username:</label></th>
          <td><input class="credent" type="text" name="ba_username" id="name" autocomplete="username"/></td>
        </tr>
        <tr>
          <th><label for="password">Password:</label></th>
          <td><input class="credent" type="password" name="ba_password" id="password" autocomplete="current-password" /></td>
        </tr>
        <tr>
          <td colspan="2"><input type="submit" id="ba_loginbut" class="blackgrad" value="OK" /><p></p></td>
        </tr>
      </table>
    </div>
  </form>

</body>
</html>
