# Renderer

Internal PoC for trusted Mermaid source only. Run from this directory.

    docker build -t renderer .
    bash ci/test-image.sh renderer

Or install Plack, GNU timeout and mmdc (with compatible Chromium) locally.
Set MMDC and PUPPETEER_EXECUTABLE_PATH if needed.

    prove -v t
    plackup -E deployment --host 127.0.0.1 -p 5001 app.psgi

With the local server running, from another shell in this directory:

    curl -fsS -H 'Content-Type: text/plain' --data-binary @t/example.mmd \
      http://127.0.0.1:5001/render/mermaid -o test.svg

Requires Content-Length, max 64 KiB. Each request starts mmdc under a
30-second timeout. Diagnostic output goes to stderr. Tests deliberately
simulate timeout and failure before running the real CLI.

Chromium needs a working sandbox in the target runtime. Verify before deployment.
No authentication or SVG sanitization. Restrict network access and validate
SVG and unique IDs before embedding in HTML. No MySite or KEDA integration yet.

## Container validation

Run `bash ci/test-image.sh renderer` after building the image. This runs the
Perl suite as the image user and checks HTTP 200 and 422 on a temporary
loopback port. The test script requires curl, git and jq. It verifies a pinned
Moby seccomp profile, allows clone, setns and unshare for Chromium's namespaces
and sets no-new-privileges. Use equivalent sandbox support in deployment. Chromium must be able to start with its sandbox enabled.

Pull requests to main, manual runs and v-prefixed tags build the image
using Carton deployment mode and npm ci. Base images and Debian packages
still follow upstream updates. Trivy reports are uploaded as artifacts.
Critical findings with an available fix block publication.

Only a pushed release tag such as `v0.1.0` publishes the validated image
to `ghcr.io/peter-kaagman/renderer:0.1.0`. Manual runs never publish.
