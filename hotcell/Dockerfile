ARG RUBY_VERSION=3.3.14
FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

LABEL cell="joffre-photos"

RUN apt-get update -qq && \
    apt-get upgrade -y --no-install-recommends && \
    apt-get install -y --no-install-recommends libvips42t64 && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

RUN groupadd --gid 10001 hotcell && \
    useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin hotcell && \
    mkdir -p /run/hotcell/cell && \
    chown -R hotcell:hotcell /run/hotcell

ENV HOME=/tmp \
    BUNDLE_PATH=/hotcell/bundle \
    BUNDLE_FROZEN=true \
    OMP_NUM_THREADS=1 \
    OMP_THREAD_LIMIT=8 \
    HOTCELL_OPERATIONS=/hotcell/operations \
    HOTCELL_DIR=/run/hotcell/cell

WORKDIR /hotcell

FROM base AS build

RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends build-essential

COPY Gemfile Gemfile.lock ./
RUN bundle install

FROM base

COPY --from=build /hotcell/bundle /hotcell/bundle
COPY Gemfile Gemfile.lock config.rb ./
COPY operations/ operations/

RUN chmod -R go-w /hotcell && \
    find / -xdev -type f -perm /06000 -exec chmod a-s {} +

USER hotcell

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["bundle", "exec", "hotcell-health"]

CMD ["bundle", "exec", "hotcell"]
