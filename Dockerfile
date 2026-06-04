ARG UBUNTU_IMAGE=ubuntu:22.04

FROM ${UBUNTU_IMAGE} AS tpm-sim-builder

ARG DEBIAN_FRONTEND=noninteractive
ARG IBMTSS_TPM_URL=https://sourceforge.net/projects/ibmswtpm2/files/ibmtpm1682.tar.gz/download

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        gcc \
        make \
        openssl \
        libssl-dev \
        zlib1g-dev \
        wget \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build/ibmtpm
RUN wget -O ibmtpm1682.tar.gz "$IBMTSS_TPM_URL" \
    && tar --no-same-owner -xzf ibmtpm1682.tar.gz \
    && make -C src \
    && install -D -m 0755 src/tpm_server /out/usr/local/bin/tpm_server

FROM ${UBUNTU_IMAGE} AS acs-builder

ARG DEBIAN_FRONTEND=noninteractive
ARG IBMTSS_URL=https://sourceforge.net/projects/ibmtpm20tss/files/ibmtss1.6.0.tar.gz/download
ARG IBMACS_URL=https://sourceforge.net/projects/ibmtpm20acs/files/ibmacs1658.tar.gz/download

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        ca-certificates \
        gcc \
        gawk \
        git \
        libc6-dev \
        libjson-c-dev \
        default-libmysqlclient-dev \
        libssl-dev \
        libtool \
        make \
        openssl \
        pkg-config \
        wget \
        zlib1g-dev \
    && ln -s /usr/include/json-c /usr/include/json \
    && rm -rf /var/lib/apt/lists/*

COPY patches/ /patches/

WORKDIR /build/ibmtss
RUN wget -O ibmtss1.6.0.tar.gz "$IBMTSS_URL" \
    && tar --no-same-owner -xzf ibmtss1.6.0.tar.gz \
    && git apply -p1 /patches/ibmtss-1.6.0-ima.patch \
    && autoreconf -i \
    && ./configure --disable-hwtpm \
    && make clean \
    && make -j"$(nproc)" \
    && make install \
    && ldconfig

WORKDIR /build/ibmacs
RUN wget -O ibmacs1658.tar.gz "$IBMACS_URL" \
    && tar --no-same-owner -xzf ibmacs1658.tar.gz \
    && ln -s /build/ibmtss/utils utils \
    && git apply -p1 /patches/ibmacs1658-custom.patch \
    && cd acs \
    && CPATH=/build/ibmtss/utils LIBRARY_PATH=/usr/local/lib LD_LIBRARY_PATH=/usr/local/lib make clientenroll client server clientlib serverlib \
    && mkdir -p /out/opt/acs /out/usr/local/lib /out/usr/local/bin \
    && cp client clientenroll server libibmclient.so* libibmserver.so* dbinit.sql imakey.der /out/opt/acs/ \
    && cp clientlib.h serverlib.h clientlib.rs serverlib.rs /out/opt/acs/ \
    && cp pcacert.pem /out/opt/acs/pcacert.example.pem \
    && cp /usr/local/lib/libibmtss*.so* /out/usr/local/lib/ \
    && cp /usr/local/bin/tss* /out/usr/local/bin/

FROM ${UBUNTU_IMAGE} AS acs-server

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        default-mysql-client \
        libjson-c5 \
        libmysqlclient21 \
        libssl3 \
        netcat-openbsd \
        procps \
        zlib1g \
    && rm -rf /var/lib/apt/lists/*

COPY --from=acs-builder /out/ /
COPY scripts/acs-server-entrypoint.sh /usr/local/bin/acs-server-entrypoint.sh

RUN chmod 0755 /usr/local/bin/acs-server-entrypoint.sh \
    && ldconfig \
    && mkdir -p /run/acs-secrets /var/lib/ibmtss /opt/acs \
    && useradd -r -d /opt/acs -s /usr/sbin/nologin acs \
    && chown -R acs:acs /opt/acs /var/lib/ibmtss

WORKDIR /opt/acs
EXPOSE 2323
ENTRYPOINT ["/usr/local/bin/acs-server-entrypoint.sh"]

FROM ${UBUNTU_IMAGE} AS tpm-sim

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        libssl3 \
        netcat-openbsd \
        zlib1g \
    && rm -rf /var/lib/apt/lists/*

COPY --from=tpm-sim-builder /out/ /
RUN mkdir -p /var/lib/ibmtpm

WORKDIR /var/lib/ibmtpm
EXPOSE 2321 2322
CMD ["/usr/local/bin/tpm_server"]
