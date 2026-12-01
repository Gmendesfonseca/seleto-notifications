ARG ELIXIR_IMAGE=hexpm/elixir:1.18.4-erlang-27.3.4.16-debian-bookworm-20260824-slim
ARG RUNTIME_IMAGE=debian:bookworm-20260824-slim

FROM ${ELIXIR_IMAGE} AS build
ENV MIX_ENV=prod
WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
COPY config/config.exs config/prod.exs config/
RUN mix deps.get --only prod && mix deps.compile

COPY priv priv
COPY lib lib
COPY config/runtime.exs config/
RUN mix release

FROM ${RUNTIME_IMAGE} AS runtime
RUN apt-get update \
    && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
RUN useradd --system --uid 10001 app
COPY --from=build --chown=app:app /app/_build/prod/rel/seleto_notifications ./

USER app
ENV PHX_SERVER=true LANG=C.UTF-8
EXPOSE 4000
CMD ["sh", "-c", "bin/seleto_notifications eval 'SeletoNotifications.Release.migrate()' && exec bin/seleto_notifications start"]
