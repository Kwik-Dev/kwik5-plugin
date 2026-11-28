# Security

## Reporting a vulnerability

Use GitHub's **Private vulnerability reporting** on this repository (Security → Report a
vulnerability), or email **support@kwiksher.com**. An advisory is preferred: it stays private from
the first message and we can fix, release and disclose in one place.

Please do not open a public issue for a vulnerability. We aim to answer within a week.

## What this repository holds, and what it cannot leak

* **The runtime is offline.** The plugin runs inside the user's Solar2D app and calls no endpoint of
  ours; there is no phone-home, and no licence check at play time (D2).
* **`kwik install` verifies.** The tarball's sha256 is checked against the release digest before a
  single file is replaced, and the swap is all-or-nothing.
* **Vendored libraries are not ours.** `kwik/extlib/` (metalua, nanostores, transition2lib, robotlegs,
  lustache, lunatest) and the MUI icon font keep their own licences; the README lists them.

## Supported versions

The latest release of each channel is supported. Kwik is pre-1.0 where it is pre-1.0 — the
`version.txt` a release stamps and `kwik version` are the truth; older tags are not patched.

## Not a security boundary

Kwik's paid product is **Kwik Cloud** (GPU time and the credit ledger). Everything in this
repository runs on the user's machine and talks to no server of ours except where the user configures
one — so a bug here is a local bug, not a leak of someone else's data.
