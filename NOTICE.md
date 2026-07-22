# NOTICE

This repository combines original work under the MIT licence with one file that is a
derivative of a GPL-2.0 project. It is **not** under a single blanket licence. See
`LICENSE`, `LICENSES/`, and `PROVENANCE.md`.

## Original work

Copyright (c) 2026 Brayden Toulouse. Licensed under the MIT licence
(`LICENSES/MIT.txt`) except where stated otherwise below.

## GPL-2.0 component

`patches/literm-eink-colourtable.patch` is a modification of **rm-literm** by
*asivery* (https://github.com/asivery/rm-literm), which is distributed under the GNU
General Public License, version 2. The patch is therefore governed by GPL-2.0
(`LICENSES/GPL-2.0.txt`), and so is any binary built from it.

Changes made, and the date, are recorded in `patches/README.md` as required by
GPLv2 §2(a). The patch targets upstream tag `v0.1.6`.

**No compiled binary derived from rm-literm is distributed in this repository.** If
one is ever distributed, it must be accompanied by the complete corresponding source
for that exact binary, this patch, the build script, the GPL-2.0 text, and the change
notices — per GPLv2 §3.

## Third-party projects referenced but not redistributed

None of the following is vendored, copied, or redistributed here. Scripts in this
repository download the official release assets at run time, on the user's own
machine. Each project's own licence governs its own code.

| Project | URL | Version referenced | Licence as understood |
|---|---|---|---|
| rm-literm | https://github.com/asivery/rm-literm | tag `v0.1.6` | GPL-2.0 |
| XOVI | https://github.com/asivery/xovi | v0.3.3 | See upstream repository |
| rm-xovi-extensions (`qt-resource-rebuilder`) | https://github.com/asivery/rm-xovi-extensions | v19-23052026 | See upstream repository |
| rm-appload | https://github.com/asivery/rm-appload | v0.4.2 | See upstream repository |
| xovi-tripletap | https://github.com/rmitchellscott/xovi-tripletap | v1.1.0 | See upstream repository |
| KOReader | https://github.com/koreader/koreader | v2026.03 (aarch64 release) | AGPL-3.0 |
| Tailscale | https://tailscale.com | 1.92.5 (arm64 static) | BSD-3-Clause |
| Dropbear SSH | https://matt.ucc.asn.au/dropbear/dropbear.html | 2025.88 (vendor-supplied on device) | MIT-style |
| `eeems/remarkable-toolchain` container image | https://github.com/Eeems-Org | `latest-rmpp` | See upstream |
| remarkable.guide | https://remarkable.guide | — | Community documentation |

Where a licence is listed as "see upstream repository", this repository makes no
assertion about it — it neither redistributes nor relies on redistributing that code.
Verify before vendoring anything.

## Vendor software

reMarkable is a trademark of reMarkable AS. This project is not affiliated with,
endorsed by, or supported by reMarkable AS. Documentation in `docs/` describes
observed behavior of vendor software (`xochitl`, `libepaper.so`, `libqsgepaper.so`,
`swupdate`) for interoperability purposes. **No vendor code, binary, byte sequence, or
firmware image is included or redistributed in this repository.**
`scripts/patch-libepaper-caps-to-esc.py` modifies a vendor file *in place on the
user's own device*; it embeds no vendor content.

## Artwork metadata

`art/` contains curation manifests only — title, artist, licence, and source URL per
work. No image files are included. Works are recorded as public domain or CC0 by their
source institution; several entries are flagged in `art/GALLERY-SOURCES.md` as
*unverified*, and those flags are preserved deliberately. Verify redistribution rights
per work before publishing any image.
