FROM --platform=linux/amd64 docker.io/library/debian:bookworm

ENV DEBIAN_FRONTEND=noninteractive

ARG GODOT_VERSION=4.6.3-stable
ARG GODOT_TEMPLATE_DIR=4.6.3.stable
ARG GODOT_CPP_TAG=10.0.1-stable
ARG GODOT_API_VERSION=4.6

RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        scons \
        git \
        curl \
        unzip \
        python3 \
        ca-certificates \
        pkg-config \
        libfontconfig1 \
        libgl1 \
        libx11-6 \
        libxcursor1 \
        libxinerama1 \
        libxi6 \
        libxrandr2 \
        libasound2 \
    && rm -rf /var/lib/apt/lists/*

# Install Godot editor/headless binary
RUN curl -fsSL "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip -q /tmp/godot.zip -d /tmp/godot \
    && mv "/tmp/godot/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -rf /tmp/godot /tmp/godot.zip

# Install export templates in world-readable XDG location so --userns=keep-id works cleanly
RUN mkdir -p "/opt/godot-xdg/godot/export_templates/${GODOT_TEMPLATE_DIR}" \
    && curl -fsSL "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_export_templates.tpz" -o /tmp/templates.tpz \
    && unzip -q /tmp/templates.tpz -d /tmp/templates \
    && mv /tmp/templates/templates/* "/opt/godot-xdg/godot/export_templates/${GODOT_TEMPLATE_DIR}/" \
    && chmod -R a+rX /opt/godot-xdg \
    && rm -rf /tmp/templates /tmp/templates.tpz

# Clone and prebuild godot-cpp static libraries for both debug and release templates
RUN git clone --depth 1 --branch "${GODOT_CPP_TAG}" https://github.com/godotengine/godot-cpp.git /opt/godot-cpp \
    && cd /opt/godot-cpp \
    && scons platform=linux arch=x86_64 api_version="${GODOT_API_VERSION}" target=template_release -j"$(nproc)" \
    && scons platform=linux arch=x86_64 api_version="${GODOT_API_VERSION}" target=template_debug -j"$(nproc)" \
    && chmod -R a+rX /opt/godot-cpp

ENV GODOT_CPP_DIR=/opt/godot-cpp \
    XDG_DATA_HOME=/opt/godot-xdg \
    XDG_CONFIG_HOME=/tmp/godot-config \
    XDG_CACHE_HOME=/tmp/godot-cache

WORKDIR /workspace
