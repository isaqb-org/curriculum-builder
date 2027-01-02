# iSAQB curriculum builder (Ruby toolchain)

A self-contained, native-Ruby toolchain for rendering iSAQB Advanced Level curricula to PDF,
HTML and (optionally) Markdown. It replaces the JVM/Gradle (`asciidoctorj`) build with native MRI `asciidoctor` +
`asciidoctor-pdf` — significantly faster, and a single pinned Docker image instead of a JDK,
Gradle, and theme submodules in every curriculum repo.

The repo lives at `isaqb-org/curriculum-builder`. It produces a multi-arch Docker image
published to the GitHub Container Registry (GHCR); curriculum repos pull a pinned digest of
that image and need nothing else installed locally.

> **Migration status:** the legacy Gradle build remains authoritative. This image is being
> rolled out and validated first; the Gradle tooling will be retired step by step once the
> image is released and tested in real curriculum repos.

## What's in the image

- **`asciidoctor` + `asciidoctor-pdf`** — pinned to explicit versions in the `Dockerfile`;
  Renovate keeps them current. No source highlighter is bundled (the curriculum sets no
  `:source-highlighter:`).
- **`extensions/`** — the render extensions and the Markdown converter, baked into `/opt/isaqb/extensions`:
  - `learning-goals-overview.rb` — builds the "Learning Goals Overview" section and tags the
    first chapter `arabic-start`. Ruby port of the legacy `SpecialTocTreeprocessor.groovy`,
    verified functionally equivalent.
  - `robust-page-numbering.rb` — roman front matter up to the first chapter, arabic after. It
    reads the `arabic-start` role set by the treeprocessor, so the two extensions must stay
    in sync.
  - `markdown-converter.rb` — an Asciidoctor converter (backend `markdown`) that writes GitHub
    Flavored Markdown. See [Markdown output](#markdown-output).
- **`pdf-theme/` and `html-theme/`** — the PDF and HTML themes, part of this repo and copied
  into `/opt/isaqb`, so curriculum repos no longer need the theme submodules. They used to live
  in the repos `isaqb-org/pdf-theme` and `isaqb-org/html-theme`, which hold their history.
- **`build.sh`** — the render matrix (format × language × suffix); the in-image `ENTRYPOINT`.
  Formats: `pdf`, `html`, `md`.
- **`build.config`** — baked as the default config; a curriculum's own `build.config` overrides it.

The image is built for both `linux/amd64` and `linux/arm64`, so it runs natively on Intel/AMD
hosts and on Apple Silicon / ARM CI alike.

## Using it from a curriculum repo

A curriculum repo consumes the published image directly: bind-mount the repo at `/project`,
pass the per-curriculum keys as environment, and let the image entrypoint render into `./build`.
Curriculum repos typically wrap this in a small build script of their own (which lives there,
not in this repo).

```bash
docker run --rm -u "$(id -u):$(id -g)" \
  -v "$PWD:/project" -w /project \
  -e CURRICULUM_FILE=curriculum-template -e LANGUAGES="DE EN" \
  ghcr.io/isaqb-org/curriculum-builder:2026              # all languages × pdf+html+md -> ./build
```

Positional arguments select a subset of the matrix:

```bash
# single format + language
docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/project" -w /project \
  -e CURRICULUM_FILE=curriculum-template \
  ghcr.io/isaqb-org/curriculum-builder:2026 pdf DE

# + suffix tag
docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/project" -w /project \
  -e CURRICULUM_FILE=curriculum-template \
  ghcr.io/isaqb-org/curriculum-builder:2026 pdf DE REMARKS
```

No JDK, Gradle, Ruby, or theme submodules required on the host.

### build.config

The few per-curriculum keys (the native equivalent of the old `build.gradle` `ext{}` block):

| Key               | Meaning                                                        | Default              |
|-------------------|----------------------------------------------------------------|----------------------|
| `CURRICULUM_FILE` | AsciiDoc root in `docs/` (no `.adoc`); also the output name     | **required** (build fails if unset) |
| `LANGUAGES`       | Space-separated languages to build                             | `DE EN`              |
| `SUFFIX_TAGS`     | Space-separated extra variants exposed as `{suffix}`           | (empty)              |
| `FORMATS`         | Space-separated output formats: `pdf`, `html`, `md`            | `pdf html md`        |
| `PREPRESS`        | PDF print/book layout (recto starts + binding margins)         | `false`              |
| `ASCIIDOCTOR_COMMON_OPTS` | Extra CLI flags passed to both `asciidoctor` and `asciidoctor-pdf` (e.g. `--trace`) | (empty) |
| `ASCIIDOCTOR_PDF_OPTS`    | Extra CLI flags passed to `asciidoctor-pdf` only               | (empty)              |
| `ASCIIDOCTOR_HTML_OPTS`   | Extra CLI flags passed to `asciidoctor` (HTML) only            | (empty)              |
| `ASCIIDOCTOR_MD_OPTS`     | Extra CLI flags passed to `asciidoctor` (Markdown) only        | (empty)              |

Precedence (highest first): `docker run -e` environment > repo `build.config` > baked default.
CI sets the version separately via `RELEASE_VERSION`.

### HTML footer

The HTML footer (version, links) and the Plausible analytics snippet come from the
`html-theme` docinfo files. The builder switches off Asciidoctor's own footer (`nofooter`);
the theme footer shows `Version {document-version}`, e.g. `2025.1-EN-20261231` for a release
or `LocalBuild-EN-20261231` for a local build. The links to About iSAQB, imprint and privacy policy
are German in `DE` documents and English in every other language (`footer_links` in `build.sh`).

### Markdown output

By default (`FORMATS="pdf html md"`) the build also produces `build/<CURRICULUM_FILE>-<lang>.md`,
e.g. for use with AI agents; set `FORMATS="pdf html"` in a curriculum's `build.config` to skip it
(or run `build.sh md EN` for Markdown only). Images are copied to
`build/images/` and referenced relatively, as for HTML.

A full build (no positional arguments) with `md` in `FORMATS` also writes `build/llms.txt`
(see [llmstxt.org](https://llmstxt.org)): the curriculum title, the release version
(`Release candidate` for `*-RC*` versions) and relative links to the Markdown files, followed by
the PDF and HTML files under `## Optional`. Relative links keep it valid wherever `build/` is
published, e.g. in a GitHub Pages subdirectory.

The Markdown is produced by `extensions/markdown-converter.rb`, a converter for Asciidoctor
itself: Asciidoctor parses the curriculum as usual (includes, language tags, conditionals,
attributes, the learning-goals overview), so the Markdown has the same content as the PDF and
HTML. Tools that convert AsciiDoc text directly (`downdoc`) or go via DocBook/HTML and pandoc
were evaluated and lose content (includes, bibliography, anchors) or produce raw HTML noise.

How AsciiDoc maps to Markdown:

- **No HTML**: the output is plain Markdown, so it reads the same in every viewer (GitHub, VS Code,
  Xcode, …) and for AI agents.
- **Metadata** for tools and agents is written as YAML front matter at the top: title, publisher,
  language, version, date, `valid-from` (if `VALID_FROM` is set), the matching PDF (if PDFs are
  built), a license note and a note that the file is generated. Fields without a value are omitted.
- **Headings** carry the section numbers of the PDF.
- **Links to websites** stay links. **Cross references** within the document become plain text,
  e.g. "LG 01-02: …" or "[Bass+2021]"; there are no anchors.
- **Tables** become GFM tables. Tables without a header row get an empty one (GFM requires a
  header); multi-line cell content is joined with "; ".
- **Admonitions** become GitHub alerts (`> [!NOTE]`), **sidebars** and **quotes** blockquotes.
- **Paragraphs and list items** are written on a single line; hard line breaks become Markdown
  line breaks (two trailing spaces).
- **Superscript/subscript** use Unicode where possible (x², CO₂), otherwise plain text (®).
- **Page breaks** and `toc::[]` are omitted; the title break becomes a space.

### Pinning the image

Curriculum repos reference the image by tag plus an explicit digest:

```sh
IMAGE="ghcr.io/isaqb-org/curriculum-builder:2026"
DIGEST="sha256:<digest from the latest release>"
```

The tag is the release **major** (the year — see [Versioning](#versioning-and-publishing)).
Pin `DIGEST` to a published digest, found on the release page or in the workflow run summary;
the digest is what guarantees a reproducible, immutable image. A Renovate custom manager in the
**curriculum** repo keeps both current — match the `IMAGE`/`DIGEST` lines of that repo's build
script and set `"datasourceTemplate": "docker"`.

## Versioning and publishing

Releases use iSAQB **calendar versioning**: `v<year>.<minor>-rev<patch>`, e.g. `v2026.1-rev0`
(major `2026`, minor `1`, patch `rev0`). A release tag publishes these image tags:
`2026.1-rev0`, `2026.1`, `2026`, and `latest`. Downstream pins the major (`:2026`) plus a digest.

`.github/workflows/build-image.yml` runs on every pull request, on push to `main`, and on
tags (plus manual `workflow_dispatch`). The build/publish split is deliberate:

- **PR / `main` / dispatch** — builds the image for **both architectures** (the arm64 image is
  cross-built under QEMU) to validate that it compiles. Nothing is pushed.
- **tag** — builds, pushes the multi-arch manifest list to `ghcr.io/<owner>/<repo>`, and
  creates a matching **GitHub release**. The release notes and the run summary both carry the
  digest to pin downstream. Because the pushed digest is the manifest-list (index) digest, a
  single pinned digest resolves to the right CPU architecture automatically.

Renovate (`renovate.json`, extending the `isaqb-org/renovate-config` preset) keeps the pinned
base image and gems current. Merge a bump, cut a release tag, and a fresh digest is published.
Theme changes are made in `html-theme/` and `pdf-theme/` here and ship with the next release.

## Local image build (development)

```bash
docker build -t ghcr.io/isaqb-org/curriculum-builder:dev .

# build for a specific platform:
docker build --platform linux/arm64 -t ghcr.io/isaqb-org/curriculum-builder:dev .
```

## Parity with the legacy Gradle build

`build.sh` reproduces the `build.gradle` attribute map and task matrix exactly (icons, version
labels, `include-configuration` tag filter, `data-uri`, compress, prepress, theme/font dirs,
HTML stylesheet), and the two extensions are ported verbatim in behaviour. PDF output has been
confirmed equivalent to the legacy build.

This checklist documents what the toolchain must reproduce — useful when validating a migration
step or investigating a rendering regression after a gem bump:

1. "Learning Goals Overview" / "Lernziele im Überblick" lists every `LG-*`/`LZ-*` goal, each
   linking to the right anchor.
2. Roman page numbers on copyright/TOC/overview, switching to arabic at the first chapter.
3. PDF outline/bookmarks and in-TOC page numbers match.
4. Fonts, theme colours, and embedded images render identically.

Markdown has no legacy counterpart. When changing `markdown-converter.rb`, check that the
output contains no HTML tags and no AsciiDoc syntax (`xref:`, `<<…>>`, `|===`, `{attribute}`)
outside code spans.
```

