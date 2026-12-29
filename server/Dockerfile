# Build from the repository root:
#   docker build -f server/Dockerfile -t gmu-message .
#
# If the web app was built before (flutter build web), it is included and
# served at the same address as the API.
FROM dart:3.13 AS build
WORKDIR /src
COPY packages packages
COPY server/pubspec.yaml server/pubspec.lock server/
WORKDIR /src/server
RUN dart pub get --enforce-lockfile
COPY server .
RUN dart build cli --target bin/server.dart --output /out
# LICENSE is only listed because COPY needs at least one file that exists.
COPY LICENSE app/build/we[b] /web/

FROM debian:trixie-slim
RUN useradd --system --uid 10001 --create-home app \
  && install --directory --owner app /data
COPY --from=build /out/bundle /app
COPY --from=build /web /web
USER app
ENV PORT=8080 DATA_DIR=/data WEB_ROOT=/web
VOLUME /data
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s \
  CMD ["bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/8080 && printf 'GET /healthz HTTP/1.0\\r\\n\\r\\n' >&3 && grep -q ' 200 ' <&3"]
ENTRYPOINT ["/app/bin/server"]
