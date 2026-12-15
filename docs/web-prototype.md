# Web prototype

Public test URL: https://pitfarcenim.scifidelityorchestra.com/four-vocals/

The existing `sidecar_nginx_proxy` terminates HTTPS with its trusted certificate
and forwards `/four-vocals/` to the private prototype server. Its persistent
host configuration is in the container's
`/etc/nginx/vhost.d/pitfarcenim.scifidelityorchestra.com`.

Export with Godot 4.7.2 and its matching Web export templates:

```sh
mkdir -p export/web
godot --headless --path . --export-debug Web export/web/index.html
```

The Web preset uses the Compatibility renderer and single-threaded WebAssembly.
It includes both `.fvsong` packages, with browser file selection for imports.
The player retains its visible **Song library** button. Rotate the phone to
landscape for playback; Safari does not automatically rotate the device.

Scores retain one SVG per package. The player rasterizes visible sections at
screen resolution, with higher-resolution sections requested when zooming.
A cache holds at most twelve 1028-by-1028 textures (approximately 49 MiB),
including filtering gutters. Nearby horizontal sections are prefetched, one
section per frame. A low-resolution preview fills any sections still loading.
Bar positions and playback continue to use the original SVG coordinates.

Godot requires HTTPS (or localhost). For private-network testing, create a TLS
certificate with the server IP in its subjectAltName, then run:

```sh
python3 scripts/serve_web.py export/web --bind SERVER_IP --port 8767 \
  --cert /path/outside/export/cert.pem --key /path/outside/export/key.pem
```

Keep the certificate and private key outside the served directory. A self-signed
certificate produces a browser warning; a publicly trusted certificate avoids
that warning. The prototype on `10.9.0.1` uses a self-signed certificate valid
for 90 days, with exports in `/home/schef/projects/four-vocals-web/public` and
the user service `four-vocals-web-https.service`.

The initial download is approximately 133 MiB. This prototype does not install
an offline service worker. Imported songs and preferences use browser storage,
which can be cleared or evicted by the browser. Actual iPhone Safari playback
and memory usage still need device testing; background playback is not promised.
