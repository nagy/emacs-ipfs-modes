# AGENTS.md — emacs-ipfs-modes

## Purpose

Emacs Lisp package for working with IPFS data in Emacs.  `cid-mode`
decodes and browses IPFS Content Identifiers as a `list-mode` detail
buffer.  `ol-cid.el` adds an Org link type and `embark-cid.el` adds
Embark actions.  The runtime floor Emacs 31.1.  The license
AGPL-3.0-or-later.  Users install, configure and key-bind the package
from `README.org`.

## Layout

- `cid-mode.el` — the only entry library.  It owns decoding, the
  ordered detail map, the `cid-link` typed value, the `cid-mode`
  renderer over `list-detail-mode`, the commands, the bookmark handler
  and the `ipfs://`/`ipns://` URL handlers.
- `ol-cid.el` — Org link type `cid:`.  Optional module.
- `embark-cid.el` — Embark target finder and actions for CIDs.
  Optional module.
- `test/` — ERT suite and the shared fixtures.
- `nix/emacs-screenshot.nix` — the README screenshot derivation.
- `flake.nix` — `nagy.emacs` config of the `github:nagy/common` flake
  part, which supplies the package build, the ERT run, the lint gate
  and the dev shell; plus the screenshot packages and their
  `nur-packages` input.

## Build and test

- `nix flake check` — the gate: `checks.cid-mode` (the package, whose
  `doCheck` runs the suite), `checks.lint` (package-lint and checkdoc)
  and `checks.treefmt`.
- `nix build` — the package alone; the ERT suite runs inside it.
- ERT alone, for a fast loop:
  `emacs -Q --batch -L . -L test -l test/cid-mode-test.el -f ert-run-tests-batch-and-exit`
- `nix build .#checks.x86_64-linux.lint` — the lint check alone.
- `nix build .#screenshot --out-link /tmp/screenshot` — regenerate the
  README image.
- `nix fmt` — formats the Nix files.  Lisp has no formatter here.
- `nix develop` — Emacs and nix in the shell.

Besides `name` and `src`, the flake states nothing about the package:
version, description, licence, homepage and maintainers come from the
header of `cid-mode.el`, and the `test/` suite is found by convention.

## Architecture

```
CID string
  -> cid--detect-prefix   (v0: no prefix, v1: multibase prefix)
  -> cid--decode-base     (bytes)
  -> cid--parse-v0 / cid--parse-v1   (varint framing)
  -> cid-info struct
  -> cid--detail-map      (ordered alist of sections)
  -> cid--render -> list-detail-render -> list-detail-mode buffer
```

### `cid-mode.el`

The decode layer takes a string and returns a `cid-info` struct.  It
touches no buffer.  The display layer builds an ordered detail alist
with `cid--detail-map`, wraps it in a `list-map-row` and prints it
through `list-detail-render`.  `cid--display` wraps the render in
`cid--unless-rendered`, keyed on the data, the hex width and the
gateway URL.  `cid--render` needs no custom section inserter: a new
data group adds an entry to the detail map.

### `ol-cid.el` and `embark-cid.el`

Both modules sit on top of `cid-mode` and call its public commands and
shared helpers only.  Neither module loads the other.  A missing
module stays quiet: `cid-mode.el` defers the Org require with
`(require 'ol-cid nil t)`, and the Embark registration runs from the
autoloads file.

### CID framing

A CIDv0 string holds a bare multihash.  The base58btc encoding, the
dag-pb codec and version 0 stay implicit.  A CIDv1 string starts with a
multibase prefix, then carries the version, codec and multihash
varints.

## Rules

### Package identity

- Keep `pname`, the file name, the provided feature and the mode name
  at `cid-mode`.  `use-package cid-mode` resolves all three.
- Keep `Version:`, the `;;; <file> --- <summary>` line,
  `SPDX-License-Identifier:`, `URL:` and `Author:` accurate in
  `cid-mode.el`.  The flake reads the package metadata from that
  header, not from `flake.nix`, and fails evaluation on a missing
  `Version:` or summary.
- Give every user-facing command an `;;;###autoload` cookie.  The ERT
  tests `cid-autoloads` and `embark-cid-autoloads` check them.

### Rendering

- `cid--detail-map` returns an ordered alist of sections.  Nested
  alists become heading sections, sequences join with commas, and
  typed values print through `list-value-text`.
- Do not edit a `cid-mode` buffer after `cid--render`.  Section
  positions stay plain integers, so an edit leaves them stale.
- Raw bytes print one offset per line in the detail map, because a
  detail value prints on one line.
- Do not signal from the detail map on bad input.  Push a message onto
  `cid-info-errors` and let the Warnings section show it.
- `cid-link` is a typed value: its `list-value-text`,
  `list-value-visit` and `list-value-things` methods own the printed
  text, the action and the `cid` and `url` things.
- `cid-mode` derives from `list-detail-mode`; keep its commands and
  bookmark setup in the derived mode body and never override
  `list-detail-copy-value` with a manual line slice.

### Dependencies and load order

- Load `ol-cid` only through `(require 'ol-cid nil t)`.  Users without
  Org must not pay for it.
- `cid-mode` requires `list-mode`, `list-mode-detail`, `list-mode-map`
  and `list-mode-value`, and `magit-section` for the imenu walk.
- Use `declare-function` only for a target that carries an autoload
  cookie.  Load the package for a private helper.
- Declare `(side-effect-free t)` on a function that reads its arguments
  only, and add `(pure t)` when the result depends on constants alone.

### Build gate

- Never silence a byte-compile warning.  Fix it.
- Do not silence the lint gate.  A new prefix family belongs in
  `lint.prefixes` in `flake.nix`, not in a blanket disable.

## Conventions

- Spell the CID character class with `(char "A-Za-z0-9")` inside `rx`.
  `package-lint` reads a bare `any` as an Emacs 31 alias.
- Prefix a private function with `cid--`.  `embark-cid` owns its own
  namespace in the lint gate.
- Order `require` forms: built-ins alphabetically, then `cl-lib`, then
  the `list-mode` libraries and `magit-section`.
- Build a keymap with `defvar-keymap` and an explicit `:parent`.  Let
  magit-section find a per-type keymap through the
  `magit-<type>-section-map` name.  Do not call `define-key` by hand.
- Use `let*` when one binding reads an earlier one.  Plain `let` under
  `lexical-binding` can not.
- Document every argument in a docstring.  `checkdoc` gates the build.
- Use the `cl-` prefixed name of a standard function.  `melpaBuild`
  can not resolve the bare name from `cl-extra`.
- Write the reason for a non-obvious choice into a comment next to the
  code.  `cid-mode.el`, `flake.nix` and `nix/emacs-screenshot.nix`
  carry their own load-bearing comments.

## Testing

- One file per source unit, named `test/<unit>-test.el`.
- Put a shared fixture into `test/cid-mode-test-helper.el`.  The
  `-helper` name keeps the file out of the `test/*-test.el` glob of the
  ERT phase, so only real tests run.
- Ship a test with every behavior change.  The suite runs inside
  `nix flake check`.
- Read the section tree, not the buffer text.  Use
  `cid-test--with-buffer`, `cid-test--section`, `cid-test--root-values`
  and `cid-test--child-values`; a detail section's value is its key path,
  so match it with `equal` and assert `(eq section old-section)` for a
  skipped render.
- Test the ordered detail map through `cid--detail-map` and the typed
  `cid-link` value through its `list-value-*` methods.
- Reach a folded section through a heading search.  `search-forward`
  skips invisible text.
- Wrap a hand-written insert in `(let ((inhibit-read-only t)) ...)`.
  The mode body makes the buffer read-only.
- Keep the known test vectors as constants at the top of
  `cid-mode-test.el`.

## Dependencies

|Dependency    |Required?|Why                                             |
|--------------|---------|------------------------------------------------|
|Emacs 31.1    |yes      |`incf`, `evenp`, `cl-defstruct`, `defvar-keymap` |
|list-mode     |yes      |the detail mode, map row and typed values       |
|magit-section |yes      |detail sections, folds and the imenu walk       |
|ol (org)      |soft     |`ol-cid.el`                                     |
|embark        |soft     |`embark-cid.el`                                 |

`melpaBuild` adds only `share/emacs/site-lisp` to `load-path`, so the
`elpa/<pkg>-<version>` directory of a requirement never arrives by
itself.  The flake part builds against a wrapped Emacs that carries
list-mode, magit-section and their closure, and the ERT phase calls
`package-initialize` for the same reason.  `Package-Requires` and the
flake's `packageRequires` name list-mode together, so the package and
its users both get the detail layer.

## Open work

- Add `dag-mode` to browse IPLD DAG nodes by following links in
  dag-pb and dag-cbor content.
- Add `ipfs-mode` to control an IPFS node: peers, pinning, files.
- Add `ipns-mode` to browse IPNS records and keys.
