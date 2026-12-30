# IncYami Scoop Bucket

A Scoop bucket for tools published by [IncYami](https://github.com/IncYami). The bucket is updated automatically when a stable release is available.

## Install

Install Scoop, then add the bucket and install Aegisub MCP:

~~~
scoop bucket add incyami https://github.com/IncYami/scoop-bucket
scoop install incyami/aegisub-mcp
~~~

To update it later:

~~~
scoop update
scoop update aegisub-mcp
~~~

## Migrate from a local manifest

If you installed Aegisub MCP using a local manifest file, uninstall that Scoop app first, add this bucket, and install the bucket-managed manifest:

~~~
scoop uninstall aegisub-mcp
scoop bucket add incyami https://github.com/IncYami/scoop-bucket
scoop install incyami/aegisub-mcp
~~~

If your existing installation was not managed by Scoop, remove or move that installation before installing from the bucket to avoid keeping two copies.

## Updates

The GitHub Actions workflow checks the latest public release hourly and can also be run manually. It accepts only stable tags in the vX.Y.Z format, verifies the published SHA-256 checksum against the downloaded executable, and updates only the manifest when the release is newer and valid. No manifest is included until the upstream project publishes a qualifying release.

The updater can also be run locally with PowerShell 7 or later:

~~~
pwsh -File scripts/update.ps1
~~~
