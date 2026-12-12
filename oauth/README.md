# OAuth 2.0 Example

## Overview

This directory contains one OAuth 2.0 example that was converted from PHP to LSP. It is based on the original sample published here: [sample-oauth2-client/github.php](https://github.com/aaronpk/sample-oauth2-client/blob/master/github.php).

## Files

- `sample-oauth2-client/github.lsp` - The LSP version of the GitHub OAuth 2.0 client example.

## How to run

Start the example with the Mako Server:

```bash
cd oauth
mako -l::sample-oauth2-client
```

For more detail on starting the Mako Server, see the [command line video tutorial](https://youtu.be/vwQ52ZC5RRg) and the [command line options documentation](https://realtimelogic.com/ba/doc/?url=Mako.html#loadapp).

After the server starts, open the HTTP URL printed in the Mako console. The OAuth flow will only complete after the GitHub OAuth application, callback URL, and client credentials have been configured.

## How it works

The example redirects the browser to GitHub without requesting additional scopes. On callback it exchanges the authorization code for a token with a POST and lists public repositories for the signed-in user.

## Notes / Troubleshooting

- Review the original tutorial for the required OAuth application configuration.
- OAuth examples typically require correct callback URLs and client credentials before the flow will succeed.
