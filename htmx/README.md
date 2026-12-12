# htmx Examples

## Overview

[htmx](https://htmx.org/) is a lightweight JavaScript library that updates parts of a page by making simple HTTP requests and swapping in server-rendered HTML. That makes it a strong match for Lua Server Pages (LSP), where the server already excels at generating HTML directly.

This directory currently contains the introductory example used in the tutorial [LSP + htmx: A Powerful Duo for Embedded Web Apps](https://realtimelogic.com/articles/LSP-htmx-A-Powerful-Duo-for-Embedded-Web-Apps).

## Files

- `introduction/index.html` - The browser-facing page for the introductory htmx example.
- `introduction/users.lsp` - Renders the user list for both direct visits and htmx requests.

## How to run

Start the introduction example with the Mako Server:

```bash
cd htmx
mako -l::introduction
```

For more detail on starting the Mako Server, see the [command line video tutorial](https://youtu.be/vwQ52ZC5RRg) and the [command line options documentation](https://realtimelogic.com/ba/doc/?url=Mako.html#loadapp).

After the server starts, open the HTTP URL printed in the Mako console.

## How it works

The Load Users link opens `users.lsp`. When htmx is available it requests a fragment and inserts the list into the current page. Following the link with JavaScript disabled opens the same list on its own page.

## Packaging for Xedge

The Xedge-compatible app in this directory is the `introduction` example. See [Xedge App Deployment](../Xedge-App-Deployment/README.md) for the detailed deployment workflow.

```bash
cd introduction
zip -D -q -u -r -9 ../htmx-introduction.zip .
```

Upload the generated ZIP with the Xedge App Upload tool.


## Notes / Troubleshooting

- If the list opens on a separate page, check whether the browser loaded htmx from the CDN.
- This example keeps the frontend intentionally small so the htmx request/response pattern is easy to inspect.
