# Release checks

Building a payload is local; publishing source or archives is a separate step.

`make package` runs static checks and builds
`dist/harmony-shell-preview.tar.gz`, containing a self-contained `harmony-shell/`
payload with `setup.sh`. It refuses to overwrite an existing archive. For a
different output name, run `python3 -B scripts/package.py --output /path/to/name.tar.gz`.
The archive contains current filesystem bytes, not just committed files. Building
it does not publish anything.

Before publishing:

1. Harmony's original code is MIT-licensed. Check `LICENSE`, `NOTICE`, and the
   retained third-party notices against the files being distributed. Preserve
   the font, Unicode data, scrolling-code, and desktop-helper notices; renaming
   runtime identifiers does not erase upstream attribution. Review provenance
   when adding or replacing bundled artwork, code, or data.
2. Review the source diff and include all intended new runtime files. The
   installer works without Git, but a Git archive includes committed files only.
   Do not archive a source checkout together with its `.git`, caches, backups,
   local settings, account data, or generated installation output.
3. Run `make check`, then the staging and isolated install commands in
   `deploy/README.md`. Repeat from an unpacked source archive with no `.git`.
   Inspect the payload manifest, file permissions, service definitions, and
   third-party notices.
4. Check a fresh isolated install, upgrade, preserved settings, backups, and
   refusal of unsafe/symlinked paths. Never use the live desktop as the installer
   test target.
5. Verify the installed panel and launcher manually on the target machine.
   Check notification-server and Polkit-agent ownership before enabling either.
   Authentication, capture, connectivity, device control, and power/session
   behavior require explicit owner-driven checks. Static validation does not
   establish them.

The old test suite is intentionally absent. Do not claim automated behavioral
coverage until its replacement exists. Record the actual distro, Quickshell,
Hyprland, and optional-feature versions verified for each release instead of
inferring support from package names or a successful file copy.
