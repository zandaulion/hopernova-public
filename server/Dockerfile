# The two images behind compose.yaml, both built from this repository:
#   game   the match server: headless Godot with only the scripts it needs
#   web    the browser game, and the nginx that serves it and guards the match server
#   docker build -f server/Dockerfile --target game -t hopernova-server .     (repository root)
# Works on Intel/AMD and ARM. The project is imported and exported once, on the machine that
# builds; only the engine binary and nginx differ between the two.

ARG GODOT_VERSION=4.8-stable

FROM --platform=$BUILDPLATFORM docker.io/library/debian:trixie-slim AS fetch
ARG GODOT_VERSION
RUN apt-get update -q && apt-get install -yq --no-install-recommends ca-certificates curl unzip
WORKDIR /dl
COPY server/godot.sha512 .
RUN set -eu; base="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}"; \
	for arch in x86_64 arm64; do \
		f="Godot_v${GODOT_VERSION}_linux.${arch}.zip"; \
		curl -fsSL --retry 3 -O "$base/$f"; \
		grep " $f\$" godot.sha512 | sha512sum -c -; \
		unzip -q "$f"; rm "$f"; mv "Godot_v${GODOT_VERSION}_linux.${arch}" "godot.${arch}"; \
	done; \
	ln -s godot.x86_64 godot.amd64

FROM --platform=$BUILDPLATFORM fetch AS templates
ARG GODOT_VERSION
RUN set -eu; f="Godot_v${GODOT_VERSION}_export_templates.tpz"; \
	curl -fsSL --retry 3 -O "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/$f"; \
	grep " $f\$" godot.sha512 | sha512sum -c -; \
	unzip -q -j "$f" templates/version.txt templates/web_nothreads_release.zip -d web-templates; rm "$f"

FROM --platform=$BUILDPLATFORM docker.io/library/debian:trixie-slim AS project
ARG BUILDARCH
RUN apt-get update -q && apt-get install -yq --no-install-recommends ca-certificates libfontconfig1
COPY --from=fetch /dl/godot.${BUILDARCH} /usr/local/bin/godot
WORKDIR /app
COPY project.godot ./
COPY scripts scripts
COPY shaders shaders
COPY scenes/server.tscn scenes/
# Fills .godot with the list of script classes; the missing pictures and sounds do not matter.
RUN godot --headless --path . --import --quit >/tmp/import.log 2>&1 || (tail -40 /tmp/import.log; exit 1)

FROM docker.io/library/debian:trixie-slim AS game
ARG TARGETARCH
LABEL org.opencontainers.image.title="Hopernova match server"
RUN apt-get update -q && apt-get install -yq --no-install-recommends ca-certificates libfontconfig1 \
	&& rm -rf /var/lib/apt/lists/* \
	&& useradd --uid 10001 --create-home hopernova \
	&& install -d -o hopernova -g hopernova /data /stats
COPY --from=fetch /dl/godot.${TARGETARCH} /usr/local/bin/godot
COPY --from=project /app /app
USER hopernova
VOLUME ["/data", "/stats"]
EXPOSE 8130
# The server rewrites live.json every 10 seconds; an old one means it hangs.
HEALTHCHECK --interval=20s --timeout=5s --start-period=30s \
	CMD test -n "$(find /stats/live.json -mmin -1 2>/dev/null)"
ENTRYPOINT ["godot", "--headless", "--path", "/app", "res://scenes/server.tscn", "--"]
CMD ["--port=8130", "--bind=0.0.0.0", "--data=/data/leaderboard.json", "--stats=/stats", "--tuning=/data/tuning.json"]

FROM --platform=$BUILDPLATFORM docker.io/library/debian:trixie-slim AS web-build
ARG BUILDARCH
ARG GODOT_VERSION
RUN apt-get update -q && apt-get install -yq --no-install-recommends ca-certificates libfontconfig1 python3
COPY --from=fetch /dl/godot.${BUILDARCH} /usr/local/bin/godot4
COPY --from=templates /dl/web-templates /root/.local/share/godot/export_templates/4.8.stable
WORKDIR /src
COPY . .
RUN tools/build-web.sh

# The stable branch, which gets the security fixes. Runs as nginx's own user (101), not root.
FROM docker.io/library/nginx:1.30-alpine AS web
LABEL org.opencontainers.image.title="Hopernova browser game"
RUN apk upgrade --no-cache \
	&& sed -i -E -e '/^user /d' -e 's#^pid .*#pid /tmp/nginx.pid;#' \
		-e 's#^http \{#http {\n    client_body_temp_path /tmp/client;\n    proxy_temp_path /tmp/proxy;\n    fastcgi_temp_path /tmp/fastcgi;\n    uwsgi_temp_path /tmp/uwsgi;\n    scgi_temp_path /tmp/scgi;#' \
		/etc/nginx/nginx.conf \
	&& chown -R 101:101 /etc/nginx/conf.d && grep -q '/tmp/nginx.pid' /etc/nginx/nginx.conf
# So a stats volume first mounted here still belongs to the match server.
COPY --from=game --chown=10001:10001 /stats /stats
COPY server/web/default.conf.template /etc/nginx/templates/default.conf.template
COPY server/web/privacy.html /usr/share/nginx/privacy/privacy.html
COPY --from=web-build /src/build/web /usr/share/nginx/html
ENV JOINS_PER_MINUTE=60 CONNECTIONS_PER_ADDRESS=40 OPERATOR_NAME="" CONTACT_EMAIL="" \
	NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1
USER 101:101
EXPOSE 8080
HEALTHCHECK --interval=20s --timeout=5s --start-period=10s CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz
