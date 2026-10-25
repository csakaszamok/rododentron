#!/bin/bash
# ELAVULT: a kiadás mostantól GitHub Actions-ből megy (.github/workflows/release.yml).
# A régi csakaszamok/rododentron Docker Hub image-ek változatlanul maradnak.

cat >&2 <<'MSG'
upload-docker.sh elavult, nem buildel és nem pushol semmit.

Új kiadás:
  1. VERSION fájl emelése (pl. 0.4.1), commit, push
  2. git tag v0.4.1 && git push origin v0.4.1
  3. a GitHub Actions felteszi: ghcr.io/csakaszamok/rododentron:0.4.1
MSG
exit 1
