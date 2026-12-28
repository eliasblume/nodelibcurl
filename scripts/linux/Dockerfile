ARG NODE_IMAGE=node:26.15.1-bookworm-slim
FROM ${NODE_IMAGE}

RUN if [ -f /etc/alpine-release ]; then \
      apk add --no-cache bash build-base ca-certificates cmake curl linux-headers perl pkgconf python3; \
    else \
      apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake curl perl pkg-config python3 \
        && rm -rf /var/lib/apt/lists/*; \
    fi

# Cache the native toolchain independently of npm and the package sources.
ENV PREFIX=/opt/nodelibcurl
COPY dependencies.sh /tmp/dependencies.sh
RUN mkdir /tmp/native && cd /tmp/native && bash /tmp/dependencies.sh && rm -rf /tmp/native
