# The machine that a probe runs on: a small Ubuntu with the tools that this repo's scripts and tests use.
# verify-run builds it and starts it with no network, so whatever a probe needs has to be in here.
# The base image is pinned. The packages are the ones that Ubuntu's archive has on the day of the build.
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd
RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    bash curl file git jq perl python3 ruby shellcheck \
  && rm -rf /var/lib/apt/lists/*
# The bash for the probe and for probe-entry, which says why. The code under test uses the normal one.
RUN install -o root -g root -m 0711 /bin/bash /usr/local/bin/sealed-bash
# What GitHub's own runners have, so text is handled here as it is in CI.
ENV LANG=C.UTF-8
COPY probe-entry /usr/local/bin/probe-entry
USER 1000:1000
ENTRYPOINT ["/usr/local/bin/probe-entry"]
