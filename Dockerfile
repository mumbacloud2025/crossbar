# Multi-stage build for Crossbar.io
FROM python:3.11-alpine AS builder

# Set environment variables for building
ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1
ENV PIP_NO_CACHE_DIR=1
ENV PIP_DISABLE_PIP_VERSION_CHECK=1

# Install build dependencies
RUN apk add --no-cache \
    build-base \
    libffi-dev \
    openssl-dev \
    musl-dev \
    libsodium-dev \
    snappy-dev \
    lmdb-dev \
    git \
    cmake \
    ninja \
    pkgconfig \
    autoconf \
    automake \
    libtool

# Set build environment variables (from setup.py)
ENV LMDB_FORCE_SYSTEM=1
ENV SODIUM_INSTALL=bundled
ENV PYUBJSON_NO_EXTENSION=1

# Create app directory
WORKDIR /app

# Copy requirements first for better caching
COPY requirements*.txt ./
COPY setup.py ./
COPY crossbar/_version.py ./crossbar/

# Install Python dependencies
RUN pip install --upgrade pip setuptools wheel
# Install core dependencies manually to avoid conflicts
RUN pip install \
    twisted[tls,conch,http2] \
    attrs \
    bcrypt \
    bitstring \
    cbor2 \
    click \
    colorama \
    constantly \
    cookiecutter \
    cryptography \
    docker \
    flask \
    humanize \
    idna>=3.4 \
    importlib-resources \
    incremental \
    iso8601 \
    jinja2 \
    jinja2-highlight \
    jsonschema \
    mistune \
    netaddr \
    numpy \
    passlib \
    prompt-toolkit \
    psutil \
    pycryptodome \
    pygments \
    pynacl \
    pyopenssl \
    pyqrcode \
    pyyaml \
    requests \
    sdnotify \
    service-identity \
    setproctitle \
    six \
    sortedcontainers \
    stringcase \
    tabulate \
    treq \
    txtorcon \
    u-msgpack-python \
    ujson \
    urllib3 \
    validate-email \
    watchdog \
    werkzeug \
    wsaccel \
    zope.interface \
    msgpack

# Install git-based dependencies directly
RUN pip install \
    git+https://github.com/crossbario/txaio.git@master \
    git+https://github.com/crossbario/py-cid.git@remove-dep-upper-limits \
    git+https://github.com/crossbario/py-multihash.git@remove-dep-version-limits \
    git+https://github.com/crossbario/autobahn-python.git@master

# Install additional required packages that aren't handled by autobahn
# Excluding XBR/blockchain packages that require LMDB
RUN pip install \
    py-ubjson \
    pytrie \
    ecdsa \
    qrcode[pil]

# Blockchain dependencies removed to avoid LMDB/CFFI issues
# XBR functionality will be disabled but core WAMP routing will work

# Copy source code
COPY . .

# Install Crossbar.io with no dependencies (already installed)
RUN pip install --no-deps .

# Production stage
FROM python:3.11-alpine AS production

# Set environment variables
ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1

# Install runtime dependencies (LMDB removed)
RUN apk add --no-cache \
    libffi \
    openssl \
    libsodium \
    snappy \
    musl

# Create non-root user
RUN addgroup -g 1000 crossbar && \
    adduser -D -s /bin/sh -u 1000 -G crossbar crossbar

# Copy installed packages from builder
COPY --from=builder /usr/local/lib/python3.11/site-packages /usr/local/lib/python3.11/site-packages
COPY --from=builder /usr/local/bin /usr/local/bin

# LMDB dependencies removed - no need for pre-compilation

# Create directories for Crossbar
RUN mkdir -p /crossbar /var/log/crossbar && \
    chown -R crossbar:crossbar /crossbar /var/log/crossbar

# Switch to non-root user
USER crossbar

# Set working directory
WORKDIR /crossbar

# Expose default Crossbar ports
EXPOSE 8080 8443 9000

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD crossbar version || exit 1

# Default command
CMD ["crossbar", "start", "--cbdir", "/crossbar/.crossbar"]