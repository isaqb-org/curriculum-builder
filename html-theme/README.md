# html-theme
HTML Theme for all asciidoc files

## Brand

The theme follows the iSAQB brand guide (1.3), with two deliberate exceptions:

- Dark mode, until isaqb.org has a dark theme. It uses palette colours only.
- Line length: the content column is about 100 characters wide (`100ch`) instead of the guide's
  55 to 75, so curricula make use of wide screens.

- `isaqb-brand-tokens.css`: the brand tokens, generated in atrium and copied unchanged from the
  isaqb.org source (`src/styles/isaqb-brand-tokens.css`). Never edit it here: when atrium changes
  something, copy the file again. `isaqb-theme.css` imports it and uses only its colours.
- `fonts/`: Montserrat 400, 400 italic, 600, 700 and 700 italic as WOFF2, Latin and Latin Extended,
  from `@fontsource/montserrat` 5.3.1 (the version isaqb.org uses). Licence: SIL Open Font
  License, `fonts/LICENSE-montserrat.txt`.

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
- `docinfo-footer.html` (end of `<body>`): the page footer with the version
  (`{document-version}`), links to About iSAQB, imprint and privacy policy (`{footer-*}`:
  texts and addresses in German or English), and the theme script. The builder sets these
  attributes. It expects Asciidoctor's own footer switched off (`nofooter`).
