#!/bin/sh
# In-image build. Renders the format x language x suffix matrix.
#   build.sh                 # all languages x formats
#   build.sh pdf DE          # single format + language
#   build.sh pdf DE REMARKS  # + suffix tag
#   build.sh md EN           # Markdown (format: pdf | html | md)
# A full build with md in FORMATS also writes build/llms.txt.
#   build.sh clean           # remove build/ outputs
# Config precedence: environment > repo build.config > baked default.
set -eu

REPO_ROOT=${REPO_ROOT:-/project}
ISAQB_HOME=${ISAQB_HOME:-/opt/isaqb}
EXT_DIR=${EXT_DIR:-$ISAQB_HOME/extensions}

# shellcheck disable=SC1091
[ -f "$REPO_ROOT/build.config" ]          && . "$REPO_ROOT/build.config"
# shellcheck disable=SC1091
[ -f "$ISAQB_HOME/build.config.default" ] && . "$ISAQB_HOME/build.config.default"

# Remove build outputs. No config required.
#   build.sh clean
if [ "${1:-}" = "clean" ]; then
  rm -rf "$REPO_ROOT/build"
  echo "cleaned build/"
  exit 0
fi

: "${CURRICULUM_FILE:?not set — set it in build.config or pass -e CURRICULUM_FILE=<docs/ AsciiDoc root, no .adoc>}"
LANGUAGES=${LANGUAGES:-"DE EN"}
SUFFIX_TAGS=${SUFFIX_TAGS:-""}
PREPRESS=${PREPRESS:-false}
FORMATS=${FORMATS:-"pdf html md"}
VALID_FROM=${VALID_FROM:-""}
ASCIIDOCTOR_COMMON_OPTS=${ASCIIDOCTOR_COMMON_OPTS:-""}
ASCIIDOCTOR_PDF_OPTS=${ASCIIDOCTOR_PDF_OPTS:-""}
ASCIIDOCTOR_HTML_OPTS=${ASCIIDOCTOR_HTML_OPTS:-""}
ASCIIDOCTOR_MD_OPTS=${ASCIIDOCTOR_MD_OPTS:-""}
VERSION=${RELEASE_VERSION:-LocalBuild}
VERSION_DATE=$(date +%Y%m%d)

DOCS="$REPO_ROOT/docs"
OUT="$REPO_ROOT/build"

PDF_THEME_DIR=${PDF_THEME_DIR:-$ISAQB_HOME/pdf-theme/themes}
PDF_FONTS_DIR=${PDF_FONTS_DIR:-$ISAQB_HOME/pdf-theme/fonts}
HTML_THEME_DIR=${HTML_THEME_DIR:-$ISAQB_HOME/html-theme}
HTML_THEME_OUT_DIR=$(basename "$HTML_THEME_DIR")
HTML_CSS=${HTML_CSS:-$HTML_THEME_DIR/isaqb-theme.css}

PAGE_NUMBERING_RB="$EXT_DIR/robust-page-numbering.rb"
LG_OVERVIEW_RB="$EXT_DIR/learning-goals-overview.rb"
MARKDOWN_RB="$EXT_DIR/markdown-converter.rb"

mkdir -p "$OUT"

# Localized " (valid from ...)" suffix from VALID_FROM (YYYY/MM/DD). Empty if
# unset or malformed. Has spaces, so it is NOT emitted via common_attrs (which
# is word-split) but appended as a single quoted -a arg in render().
format_validity() {
  vf_lang=$1
  [ -z "$VALID_FROM" ] && return 0
  case "$VALID_FROM" in
    [0-9][0-9][0-9][0-9]/[0-9][0-9]/[0-9][0-9]) ;;
    *) return 0 ;;
  esac
  vf_year=${VALID_FROM%%/*}
  vf_rest=${VALID_FROM#*/}
  vf_mnum=${vf_rest%%/*}; vf_mnum=${vf_mnum#0}
  vf_day=${vf_rest#*/};   vf_day=${vf_day#0}
  { [ "$vf_mnum" -ge 1 ] && [ "$vf_mnum" -le 12 ]; } 2>/dev/null || return 0
  if [ "$vf_lang" = "DE" ]; then
    set -- Januar Februar März April Mai Juni Juli August September Oktober November Dezember
    # shellcheck disable=SC1083 # deferred ${N} expansion via eval, not a literal brace
    eval vf_mname=\${"$vf_mnum"}
    # shellcheck disable=SC2154 # vf_mname assigned indirectly via eval above
    printf '%s' " (Gültig ab ${vf_day}. ${vf_mname} ${vf_year})"
  else
    set -- January February March April May June July August September October November December
    # shellcheck disable=SC1083 # deferred ${N} expansion via eval, not a literal brace
    eval vf_mname=\${"$vf_mnum"}
    # shellcheck disable=SC2154 # vf_mname assigned indirectly via eval above
    printf '%s' " (valid from ${vf_mname} ${vf_day}, ${vf_year})"
  fi
}

# Link texts and addresses of the HTML footer (html-theme/docinfo-footer.html) in the language of
# the document; every language other than DE gets English.
footer_links() {
  case "$1" in
    DE)
      footer_nav_label="Über diese Website"
      footer_about="Über iSAQB®";              footer_about_url="https://www.isaqb.org/de/ueber-uns/"
      footer_imprint="Impressum";              footer_imprint_url="https://www.isaqb.org/de/impressum/"
      footer_privacy="Datenschutzerklärung";   footer_privacy_url="https://www.isaqb.org/de/datenschutzerklaerung/"
      ;;
    *)
      footer_nav_label="About this site"
      footer_about="About iSAQB®";             footer_about_url="https://www.isaqb.org/about/"
      footer_imprint="Imprint";                footer_imprint_url="https://www.isaqb.org/imprint/"
      footer_privacy="Privacy policy";         footer_privacy_url="https://www.isaqb.org/privacy-policy/"
      ;;
  esac
}

common_attrs() {
  lang=$1; suffix=$2
  file_version="${VERSION}-${lang}"
  printf '%s' \
    "-a icons=font \
     -a version-label= \
     -a revnumber=${file_version} \
     -a revdate=${VERSION_DATE} \
     -a currentDate=${VERSION_DATE} \
     -a release-version=${VERSION} \
     -a language=${lang} \
     -a curriculumFileName=${CURRICULUM_FILE} \
     -a allow-uri-read \
     -a include-configuration=tags=**;${lang};!* \
     -a suffix=${suffix}"
}

# Copy docs/images to build/images once (referenced relatively by HTML and Markdown).
copy_images() {
  [ -d "$OUT/images" ] || [ ! -d "$DOCS/images" ] || {
    mkdir -p "$OUT/images"
    cp -r "$DOCS/images/." "$OUT/images/"
  }
}

lower() { echo "$1" | tr '[:upper:]' '[:lower:]'; }

# Output file name without extension, e.g. curriculum-remarks-en
base_name() {
  printf '%s%s-%s' "$CURRICULUM_FILE" "${2:+-$(lower "$2")}" "$(lower "$1")"
}

render() {
  format=$1; lang=$2; suffix=$3
  case "$format" in
    pdf|html|md) ;;
    *) echo "unknown format '$format' (expected: pdf, html, md)" >&2; exit 1 ;;
  esac
  name=$(base_name "$lang" "$suffix")

  docver="${VERSION}-${lang}-${VERSION_DATE}$(format_validity "$lang")"

  # shellcheck disable=SC2046
  if [ "$format" = "pdf" ]; then
    set -- $(common_attrs "$lang" "$suffix") \
      -a compress \
      -a pdf-themesdir="$PDF_THEME_DIR" -a pdf-theme=isaqb \
      -a pdf-fontsdir="$PDF_FONTS_DIR" \
      -a "document-version=$docver"
    [ "$PREPRESS" = "true" ] && set -- "$@" -a prepress
    # shellcheck disable=SC2086 # intentional word-splitting: *_OPTS may hold multiple CLI flags
    set -- "$@" $ASCIIDOCTOR_COMMON_OPTS $ASCIIDOCTOR_PDF_OPTS
    asciidoctor-pdf -r "$PAGE_NUMBERING_RB" -r "$LG_OVERVIEW_RB" \
      --base-dir "$DOCS" -D "$OUT" "$@" "$DOCS/${CURRICULUM_FILE}.adoc"
    mv "$OUT/${CURRICULUM_FILE}.pdf" "$OUT/${name}.pdf"
  elif [ "$format" = "md" ]; then
    copy_images
    set -- $(common_attrs "$lang" "$suffix")
    # Metadata for the front matter: the PDF of the same language (only if PDFs are built) and
    # the validity date (only if VALID_FROM is a valid YYYY/MM/DD date).
    case " $FORMATS " in
      *" pdf "*) set -- "$@" -a "md-pdf-file=${name}.pdf" ;;
    esac
    [ -n "$(format_validity "$lang")" ] && set -- "$@" -a "md-valid-from=$(echo "$VALID_FROM" | tr / -)"
    # shellcheck disable=SC2086 # intentional word-splitting: *_OPTS may hold multiple CLI flags
    set -- "$@" $ASCIIDOCTOR_COMMON_OPTS $ASCIIDOCTOR_MD_OPTS
    asciidoctor -r "$MARKDOWN_RB" -r "$LG_OVERVIEW_RB" -b markdown \
      --base-dir "$DOCS" -D "$OUT" "$@" "$DOCS/${CURRICULUM_FILE}.adoc"
    mv "$OUT/${CURRICULUM_FILE}.md" "$OUT/${name}.md"
  else
    [ -d "$OUT/$HTML_THEME_OUT_DIR/fonts" ] || [ ! -d "$HTML_THEME_DIR/fonts" ] || {
      mkdir -p "$OUT/$HTML_THEME_OUT_DIR"
      cp -r "$HTML_THEME_DIR/fonts" "$OUT/$HTML_THEME_OUT_DIR/"
    }
    [ -f "$OUT/$HTML_THEME_OUT_DIR/isaqb-theme.js" ] || [ ! -f "$HTML_THEME_DIR/isaqb-theme.js" ] || {
      mkdir -p "$OUT/$HTML_THEME_OUT_DIR"
      cp "$HTML_THEME_DIR/isaqb-theme.js" "$OUT/$HTML_THEME_OUT_DIR/"
    }
    # Brand tokens from atrium, @imported by the theme CSS
    [ -f "$OUT/$HTML_THEME_OUT_DIR/isaqb-brand-tokens.css" ] || [ ! -f "$HTML_THEME_DIR/isaqb-brand-tokens.css" ] || {
      mkdir -p "$OUT/$HTML_THEME_OUT_DIR"
      cp "$HTML_THEME_DIR/isaqb-brand-tokens.css" "$OUT/$HTML_THEME_OUT_DIR/"
    }
    [ -f "$OUT/$HTML_THEME_OUT_DIR/favicon.png" ] || [ ! -f "$HTML_THEME_DIR/favicon.png" ] || {
      mkdir -p "$OUT/$HTML_THEME_OUT_DIR"
      cp "$HTML_THEME_DIR/favicon.png" "$OUT/$HTML_THEME_OUT_DIR/"
    }
    # Theme images (e.g. the header logo), referenced relative to the CSS
    [ -d "$OUT/$HTML_THEME_OUT_DIR/images" ] || [ ! -d "$HTML_THEME_DIR/images" ] || {
      mkdir -p "$OUT/$HTML_THEME_OUT_DIR"
      cp -r "$HTML_THEME_DIR/images" "$OUT/$HTML_THEME_OUT_DIR/"
    }

    copy_images

    set -- $(common_attrs "$lang" "$suffix") \
      -a linkcss \
      -a stylesdir="$HTML_THEME_OUT_DIR" \
      -a stylesheet="$(basename "$HTML_CSS")" \
      -a copycss="$HTML_CSS" \
      -a favicon="$HTML_THEME_OUT_DIR/favicon.png" \
      -a docinfodir="$HTML_THEME_DIR" \
      -a docinfo=shared \
      -a iconfont-remote! \
      -a iconfont-name="$(basename "$HTML_CSS" .css)" \
      -a nofooter \
      -a "document-version=$docver"
    footer_links "$lang"
    set -- "$@" \
      -a "footer-nav-label=$footer_nav_label" \
      -a "footer-about=$footer_about" -a "footer-about-url=$footer_about_url" \
      -a "footer-imprint=$footer_imprint" -a "footer-imprint-url=$footer_imprint_url" \
      -a "footer-privacy=$footer_privacy" -a "footer-privacy-url=$footer_privacy_url"
    # icons=font makes Asciidoctor link an icon-font stylesheet ({stylesdir}/{iconfont-name}.css).
    # The theme draws the admonition icons itself, so that link points to the theme stylesheet.
    # shellcheck disable=SC2086 # intentional word-splitting: *_OPTS may hold multiple CLI flags
    set -- "$@" $ASCIIDOCTOR_COMMON_OPTS $ASCIIDOCTOR_HTML_OPTS
    asciidoctor -r "$LG_OVERVIEW_RB" \
      --base-dir "$DOCS" -D "$OUT" "$@" \
      "$DOCS/index.adoc" "$DOCS/${CURRICULUM_FILE}.adoc"
    mv "$OUT/${CURRICULUM_FILE}.html" "$OUT/${name}.html"
  fi
  echo "  -> build/${name}.${format}"
}

# llms.txt (https://llmstxt.org): index of the built files for AI agents. Links are
# relative, so they work wherever build/ is published (e.g. GitHub Pages subdirectories).
write_llms_txt() {
  case " $FORMATS " in *" md "*) ;; *) return 0 ;; esac

  # Title from the front matter (after the opening --- in line 1, up to the closing ---) of the
  # first English Markdown, or of the first one
  title_variant=${variants%% *}
  for v in $variants; do
    case "$v" in EN:*) title_variant=$v; break ;; esac
  done
  title=$(sed -n '2,/^---$/s/^title: "\(.*\)"$/\1/p' \
    "$OUT/$(base_name "${title_variant%%:*}" "${title_variant#*:}").md" \
    | sed 's/\\"/"/g; s/\\\\/\\/g')

  case "$VERSION" in
    LocalBuild) kind="Local build" ;;
    *-RC*)      kind="Release candidate $VERSION" ;;
    *)          kind="Release $VERSION" ;;
  esac

  {
    printf '# %s\n\n' "${title:-$CURRICULUM_FILE}"
    printf '> %s of this iSAQB curriculum. Each Markdown file contains the complete curriculum in one language.\n\n' "$kind"
    printf '## Curriculum\n\n'
    for v in $variants; do
      lang=${v%%:*}; sfx=${v#*:}
      name=$(base_name "$lang" "$sfx")
      printf -- '- [%s](%s.md)\n' "$lang${sfx:+ ($sfx)}" "$name"
    done

    # PDF and HTML files, if built
    optional=
    for fmt in pdf html; do
      case " $FORMATS " in *" $fmt "*) ;; *) continue ;; esac
      [ -n "$optional" ] || { printf '\n## Optional\n\n'; optional=1; }
      for v in $variants; do
        file="$(base_name "${v%%:*}" "${v#*:}").$fmt"
        printf -- '- [%s](%s)\n' "$file" "$file"
      done
    done
  } > "$OUT/llms.txt"
  echo "  -> build/llms.txt"
}

if [ "$#" -ge 2 ]; then
  render "$1" "$2" "${3:-}"
  exit 0
fi

# Every language x suffix variant as LANG:SUFFIX (suffix may be empty)
variants=
for lang in $LANGUAGES; do
  for sfx in ${SUFFIX_TAGS:--}; do
    [ "$sfx" = "-" ] && sfx=
    variants="${variants:+$variants }$lang:$sfx"
  done
done

for fmt in $FORMATS; do
  for v in $variants; do
    lang=${v%%:*}; sfx=${v#*:}
    echo "[$fmt $lang${sfx:+ $sfx}]"; render "$fmt" "$lang" "$sfx"
  done
done

write_llms_txt
