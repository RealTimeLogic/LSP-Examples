<?lsp

if request:method() ~= "GET" then
   -- Assume upload request. See code in .preload for more information.
   app.upload(request) -- Does not return.
end
-- Else: run LSP page and emit data below.


--[[
The HTML below is split into 3 sections. The first section is for
managing a standard HTTP file upload form. The two last sections are
used by JavaScript in browsers that support drag and drop upload. The
two last sections are set to be invisible by CSS in style.css and will
not show up in browsers that do not have JavaScript enabled or that do
not support drag and drop upload. See the JavaScript code in upload.js
for more information.

1: "uploadform" is for the standard HTTP file upload form.

2: "dropbox" shows a CSS-styled drop target when enabled by JS.

3: "upload" shows the upload progress bar, when enabled by JS.
--]]


?>
<!DOCTYPE html>
<html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <link type="text/css" href="style.css" rel="Stylesheet" />
    <script type="text/javascript" src="upload.js"></script>
  </head>
  <body>

    <p>Documentation: <a target="_blank" href="doc/README.html">README.html</a></p>

    <div id="uploadform">
      <div class="rtltmb">Upload Firmware</div>
      <div class="marg">
        <form method='post' enctype='multipart/form-data'>
          <p> <label for='file'>Firmware ZIP file</label> <input id='file' type='file' name='file' accept='.zip' required/></p>
          <input type='Submit' value='Upload' class="blackgrad"/>
        </form>
      </div>
    </div>


    <div id="dropbox">
      <div class="dropicon" aria-hidden="true">&#8679;</div>
      <p>Drag and drop to upload firmware.</p>
      <p><button id="showform" type="button">Show upload form</button></p>
    </div>


    <div id="upload">
      <table>
        <tr>
          <td>Uploading:&nbsp;<span id="uploading"></span></td>
        </tr>
        <tr>
          <td>
            <div class="progressbar">
              <div id="progressbar" class="progressbar-completed" style="width:0;"
                   role="progressbar" aria-label="Upload progress"
                   aria-valuemin="0" aria-valuemax="100" aria-valuenow="0">
                <div>&nbsp;</div>
              </div>
            </div>
          </td>
        </tr>
      </table>
    </div>
  </body>
</html>
