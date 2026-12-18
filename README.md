# Site content for adebateman.org

This repo contains the source code for https://adebateman.org/.

To build, run `build.sh` to create the minified version of the home page.


## Container image

Pushes to `main` build `ghcr.io/adrianba/adebateman.org` (`latest` and `sha-<short>`) from the
committed `dist/` and `nginx.conf`. Run `build.sh` and commit `dist/` before pushing content
changes. Test locally with `docker build -t adebateman-org:test . && sh scripts/test-nginx.sh adebateman-org:test`.
