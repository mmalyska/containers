# dbimport, the core SQL and the module SQL are built from the same commits as the worldserver image, so the
# database matches the code that runs on it. Keep the ARGs below equal to those in
# apps/azerothcore-worldserver/Dockerfile: Renovate bumps both in the same weekly PR.
FROM acore/ac-wotlk-worldserver:master@sha256:fadeffc66392e754d959af020e4c46037f904399d35bf771153a5ebae860c7f0 AS builder

# renovate: datasource=git-refs depName=https://github.com/azerothcore/azerothcore-wotlk
ARG AZEROTHCORE_SHA=f8b70859cfb6e4aa0ecdc71f75b47a4db63941e2
# renovate: datasource=git-refs depName=https://github.com/azerothcore/mod-solocraft
ARG MOD_SOLOCRAFT_SHA=59588838988d1b74111d26670d99d0e649014b93
# renovate: datasource=git-refs depName=https://github.com/azerothcore/mod-ah-bot
ARG MOD_AHBOT_SHA=d03dc5fac920b7f3b1a083fe82ee2bdfdd17c913
# renovate: datasource=git-refs depName=https://github.com/azerothcore/mod-transmog
ARG MOD_TRANSMOG_SHA=3cf24cf77d7df81e3f4e8f04b5e8f1b73d11682c

USER root
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential libtool cmake-data cmake clang \
    git curl unzip openssl \
    default-mysql-client default-libmysqlclient-dev libmysql++-dev \
    libboost-all-dev libssl-dev \
    libreadline-dev zlib1g-dev libbz2-dev libncurses5-dev liblzma-dev \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /azerothcore-src

RUN git init . \
 && git remote add origin https://github.com/azerothcore/azerothcore-wotlk \
 && git fetch --depth 1 origin ${AZEROTHCORE_SHA} \
 && git checkout FETCH_HEAD \
 && git init modules/mod-solocraft \
 && git -C modules/mod-solocraft remote add origin https://github.com/azerothcore/mod-solocraft \
 && git -C modules/mod-solocraft fetch --depth 1 origin ${MOD_SOLOCRAFT_SHA} \
 && git -C modules/mod-solocraft checkout FETCH_HEAD \
 && git init modules/mod-ah-bot \
 && git -C modules/mod-ah-bot remote add origin https://github.com/azerothcore/mod-ah-bot \
 && git -C modules/mod-ah-bot fetch --depth 1 origin ${MOD_AHBOT_SHA} \
 && git -C modules/mod-ah-bot checkout FETCH_HEAD \
 && git init modules/mod-transmog \
 && git -C modules/mod-transmog remote add origin https://github.com/azerothcore/mod-transmog \
 && git -C modules/mod-transmog fetch --depth 1 origin ${MOD_TRANSMOG_SHA} \
 && git -C modules/mod-transmog checkout FETCH_HEAD

# Only the dbimport tool: no servers, scripts or module code. The module SQL is read at run time from
# /azerothcore/modules (see import-with-modules.sh).
RUN cmake -B cmake-build \
      -DCMAKE_INSTALL_PREFIX=/azerothcore/env/dist \
      -DAPPS_BUILD=none \
      -DTOOLS_BUILD=db-only \
      -DSCRIPTS=none \
      -DMODULES=none \
      -DCMAKE_BUILD_TYPE=RelWithDebInfo \
      -DCMAKE_CXX_COMPILER=clang++ \
      -DCMAKE_C_COMPILER=clang \
      -DBoost_USE_STATIC_LIBS=ON \
 && cmake --build cmake-build --target install -j$(nproc)

# The upstream db-import image is its runtime (same Ubuntu and libraries as the builder) with the source's
# data/ and modules/ and the dbimport binary; replace all three with the pinned ones.
FROM acore/ac-wotlk-db-import:master@sha256:cf6df36e73af76343bb9d15dfd4acf1cbe57c6f1c51b1d0fffb147dd29f84e55
USER root
RUN rm -rf /azerothcore/data /azerothcore/modules
COPY --from=builder --chown=acore:acore /azerothcore-src/data /azerothcore/data
COPY --from=builder --chown=acore:acore /azerothcore-src/modules/mod-solocraft /azerothcore/modules/mod-solocraft
COPY --from=builder --chown=acore:acore /azerothcore-src/modules/mod-ah-bot /azerothcore/modules/mod-ah-bot
COPY --from=builder --chown=acore:acore /azerothcore-src/modules/mod-transmog /azerothcore/modules/mod-transmog
COPY --from=builder --chown=acore:acore /azerothcore/env/dist/bin/dbimport /azerothcore/env/dist/bin/dbimport
COPY --from=builder /azerothcore/env/dist/etc/dbimport.conf.dist /azerothcore/env/ref/etc/dbimport.conf.dist
COPY --chmod=755 apps/azerothcore-db-import/import-with-modules.sh /import-with-modules.sh
USER acore
CMD ["/import-with-modules.sh"]
