# Renderer

Internal PoC for trusted Mermaid source only. Run from this directory.

    docker build -t renderer .
    docker run --rm --init renderer prove -v t
    docker run --rm --init -p 127.0.0.1:5001:5000 renderer

Or install Plack, GNU timeout and mmdc (with compatible Chromium) locally.
Set MMDC and PUPPETEER_EXECUTABLE_PATH if needed.

    prove -v t
    plackup -E deployment --host 127.0.0.1 -p 5001 app.psgi

From another shell in this directory:

    curl -fsS -H 'Content-Type: text/plain' --data-binary @t/example.mmd \
      http://127.0.0.1:5001/render/mermaid -o test.svg

Requires Content-Length, max 64 KiB. Each request starts mmdc under a
30-second timeout. Diagnostic output goes to stderr. Tests deliberately
simulate timeout and failure before running the real CLI.

Chromium needs a working sandbox in the target runtime. Verify before deployment.
No authentication or SVG sanitization. Restrict network access and validate
SVG and unique IDs before embedding in HTML. No MySite or KEDA integration yet.
