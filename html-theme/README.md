# html-theme
HTML Theme for all asciidoc files

## Themed images

Add `role=theme-swap` (AsciiDoc) or `class="theme-swap"` (HTML) to an image and
provide a dark variant named `<name>-dark.<ext>` next to it. In dark mode the
theme loads the dark variant automatically.

This works for link-based image builds only. Curriculum HTML built with
`-a data-uri` inlines images as base64, so there is no filename to rewrite and
the swap is a no-op.

## Docinfo (head and footer)

Asciidoctor inserts these files when rendering with `docinfo=shared` and `docinfodir` set to
this theme (the curriculum-builder does both):

- `docinfo.html` (`<head>`): Plausible analytics, cookie-free. The script loads only on
  `public.isaqb.org`, so local builds, downloaded copies and other sites using this theme send
  nothing.
- `docinfo-footer.html` (end of `<body>`): the page footer with version, Git commit and build
  date, links to About iSAQB, imprint and privacy policy, and the theme script. It expects the
  attributes `release-version` and `build-commit-html` from the builder, and
  Asciidoctor's own footer switched off (`nofooter`).
