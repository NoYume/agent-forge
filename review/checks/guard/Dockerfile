# The machine that the guard's commands run on: the verifier's image with zsh, in which Claude Code runs its
# commands on a Mac. VERIFIER is a tag of the image that `verify-run image` builds.
ARG VERIFIER
FROM ${VERIFIER}
USER root
RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends zsh \
  && rm -rf /var/lib/apt/lists/*
USER 1000:1000
ENTRYPOINT []
