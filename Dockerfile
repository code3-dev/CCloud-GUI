# syntax=docker/dockerfile:1
# Build the Linux release bundle for CCloud GUI with Flutter.
# The Windows .exe setup cannot be built inside a Linux container.
# Build the Windows setup on Windows with Inno Setup (windows/installer/CCloud.iss).

FROM ghcr.io/gmeligio/flutter-linux:3.50.2 AS builder

USER root
RUN git config --global --add safe.directory /home/flutter/sdks/flutter || true
RUN git config --global --add safe.directory '*' || true

# System libraries required by Flutter Linux desktop.
# The upstream image runs as a non-root user without write access to
# /var/lib/apt/lists, so recreate it with correct ownership first.
# ca-certificates is updated so https://pub.dev TLS checks pass in the container.
RUN mkdir -p /var/lib/apt/lists/partial \
    && chown -R _apt:root /var/lib/apt/lists 2>/dev/null || true; \
    apt-get update || apt-get update; \
    ok=0; \
    for run in 1 2 3 4 5 6; do \
      if apt-get install -y --no-install-recommends --fix-missing ca-certificates clang cmake ninja-build pkg-config make libgtk-3-dev liblzma-dev libmpv-dev; then ok=1; break; fi; \
      sleep 5; \
    done; \
    test "$ok" = 1 \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# pub.dev is blocked / intercepted on this network (TLS certificate error),
# so use the official Flutter pub mirror.
ENV PUB_HOSTED_URL=https://pub.flutter-io.cn \
    FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn

COPY pubspec.yaml pubspec.lock ./
# Retry: a transient TLS/network error to pub.dev must not stop the build.
RUN for i in 1 2 3 4 5; do flutter pub get && break || { echo "pub get attempt $i failed, retrying..."; sleep 10; }; done; \
    ls .dart_tool/package_config.json

COPY . .
RUN for i in 1 2 3 4 5; do flutter pub get && break || { echo "pub get attempt $i failed, retrying..."; sleep 10; }; done \
    && flutter build linux --release

# Export the bundle through a scratch stage so it can be copied out with
# BuildKit --output, without running the app.
FROM scratch AS export-bundle
COPY --from=builder /app/build/linux/x64/release/bundle/ /
