# Base image pinned to an explicit version + multi-arch manifest digest.
# Renovate's Docker manager keeps both the tag and the digest current.
FROM ruby:4.1.0-alpine3.24@sha256:cca515f22ca9f8ca59a9b628da72b655a61d410508b852bad93496cde9800d4e AS builder
ENV GEM_HOME=/opt/gems
ENV PATH=$GEM_HOME/bin:$PATH

RUN apk add --no-cache build-base \
 && gem install --no-document asciidoctor:2.0.26 asciidoctor-pdf:2.3.28

FROM ruby:4.1.0-alpine3.24@sha256:cca515f22ca9f8ca59a9b628da72b655a61d410508b852bad93496cde9800d4e
ENV GEM_HOME=/opt/gems
ENV PATH=$GEM_HOME/bin:$PATH

COPY --from=builder /opt/gems            /opt/gems
COPY pdf-theme/  /opt/isaqb/pdf-theme/
COPY html-theme/ /opt/isaqb/html-theme/
COPY extensions/   /opt/isaqb/extensions/
COPY build.sh      /opt/isaqb/build.sh
COPY build.config  /opt/isaqb/build.config.default

WORKDIR /project
ENTRYPOINT ["sh", "/opt/isaqb/build.sh"]
CMD []
