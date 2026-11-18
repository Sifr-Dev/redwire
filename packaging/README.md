# Packaging

Source recipes for redwire 0.1.1. No channel has been submitted to a
distribution, nothing here is signed, and there is no AUR recipe: the AUR is
out of scope for this repository.

| Channel  | Recipe                                | Built package                    | State on this host |
| -------- | ------------------------------------- | -------------------------------- | ------------------ |
| Arch     | `arch/PKGBUILD`                       | `redwire-0.1.1-1-x86_64.pkg.tar.zst` | built with `makepkg`, payload extracted and run |
| Debian   | `debian/`                             | `redwire_0.1.1-1_amd64.deb`      | built, installed into a temporary dpkg root, server and CLI smoke-tested |
| Fedora   | `fedora/redwire.spec`                 | `redwire-0.1.1-1.x86_64.rpm`     | built with `%check`, `rpm -qpl` inspected, extracted and run |
| openSUSE | `opensuse/redwire.spec`               | `redwire-0.1.1-0.x86_64.rpm`     | built with `%check`, `rpm -qpl` inspected, extracted and run |
| Gentoo   | `gentoo/redwire-0.1.1.ebuild`         | source ebuild                    | compiled and tested from the tag tarball outside Portage; not emerged |
| Nix      | `nix/default.nix`                     | `/nix/store/…-redwire-0.1.1`     | built with `buildGoModule`, full suite in `checkPhase`, binary run |

Every channel installs the same payload: one `redwire` binary in `/usr/bin`
plus the MIT licence and README in the distribution's usual documentation
directory.

- Arch: `/usr/bin/redwire`, `/usr/share/licenses/redwire/LICENSE`
- Debian: `/usr/bin/redwire`, `/usr/share/doc/redwire/{README.md,copyright,changelog.Debian.gz}`
- Fedora, openSUSE: `/usr/bin/redwire`, `/usr/share/doc/redwire-0.1.1/README.md`,
  `/usr/share/licenses/redwire-0.1.1/LICENSE`
- Gentoo: `/usr/bin/redwire`, `/usr/share/doc/redwire/{README.md,LICENSE}`
- Nix: `/nix/store/…-redwire-0.1.1/bin/redwire`

The Debian, RPM and Arch builds set `CGO_ENABLED=0` and are statically linked.
The Nix build keeps the nixpkgs toolchain defaults and therefore links the
nixpkgs glibc.

## Version and source

The current release tag is `v0.1.1`, so every recipe builds the tag tarball,
never a branch or a commit archive. The tag is the only source of truth: no
recipe patches the tree.

| Item | Value |
| --- | --- |
| Tarball | `https://github.com/Sifr-Dev/redwire/archive/refs/tags/v0.1.1.tar.gz` |
| SHA256 | `fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b` |
| Size | 23715 bytes |
| BLAKE2B | `bd9889a7a7b9c5b28c694e957c08719866396d0d0282da7384a63b6c862ea1ba232b18c97391272aec505145f48c2bba048df07a850ab926d21d99fa77664087` |
| Archive root | `redwire-0.1.1` |
| Go requirement | `go.mod` declares `go 1.26.3`; built here with Go 1.27.4 |
| Modules | none: `go.mod` has no `require` block and there is no `go.sum` |

`cmd/redwire` imports only the standard library. Every channel therefore builds
and tests with no network access and no vendor tree.

### There is no version flag

The command dispatcher accepts only `server` and `cli`. `redwire --version`
prints `unknown subcommand "--version"` and the usage block, and exits 2. No
recipe stamps a version, and none patches one in, because the build has to stay
identical to the tag. The package metadata is the only version.

The install check is therefore the server help plus a live round trip:

```sh
redwire server -h            # flag defaults, exit 0
redwire cli -addr … PING     # PONG against a running server
```

### Pinned hashes

| Purpose | Value |
| --- | --- |
| Tarball SHA256 (Arch, Debian, Gentoo, both specs) | `fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b` |
| Gentoo `Manifest` BLAKE2B | `bd9889a7a7b9c5b28c694e957c08719866396d0d0282da7384a63b6c862ea1ba232b18c97391272aec505145f48c2bba048df07a850ab926d21d99fa77664087` |
| Nix `fetchFromGitHub` NAR hash | `sha256-nHoZUptwW2ZxM54T9k2oZhP+w5SYS74iZY5HkG7qnTE=` |
| Nix `vendorHash` | `null` |

The Nix source hash is the NAR hash of the unpacked tag tree, not the tarball
hash. `vendorHash` is `null` and not a hash because there is nothing to vendor:
a first build with `lib.fakeHash` reported `go: no dependencies to vendor` and
then `vendor folder is empty, please set 'vendorHash = null;'`, which is what
nixpkgs requires. If `go.mod` ever gains a requirement, replace `null` with the
hash reported by a `lib.fakeHash` build.

## Rebuilding

### Debian

On a Debian or Ubuntu host with `debhelper` and a Go 1.26+ toolchain:

```sh
tar xf redwire-0.1.1.tar.gz
cp -a packaging/debian redwire-0.1.1/debian
cd redwire-0.1.1
dpkg-buildpackage -us -uc -b
```

The verified path on this host does not need debhelper:

```sh
packaging/debian/build-deb.sh [output-directory]   # default: dist/
dpkg-deb -I dist/redwire_0.1.1-1_amd64.deb
dpkg-deb -c dist/redwire_0.1.1-1_amd64.deb
```

The script verifies the tarball SHA256, then runs the build, test and install
targets from `debian/rules` with `make`, stages the tree, writes the control
file and `md5sums`, and calls `dpkg-deb --build --root-owner-group`.
`REDWIRE_TARBALL=/path/to/redwire-0.1.1.tar.gz` reuses a local copy instead of
downloading.

### Fedora

```sh
topdir=$(mktemp -d)
mkdir -p "$topdir"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
curl -fsSL https://github.com/Sifr-Dev/redwire/archive/refs/tags/v0.1.1.tar.gz \
  -o "$topdir/SOURCES/redwire-0.1.1.tar.gz"
rpmbuild -ba --define "_topdir $topdir" packaging/fedora/redwire.spec
rpm -qpl "$topdir"/RPMS/x86_64/redwire-0.1.1-1.x86_64.rpm
```

Drop `--nodeps` on a real Fedora builder with `golang >= 1.26`.

### openSUSE

Same recipe with `packaging/opensuse/redwire.spec`; its `BuildRequires` is the
`golang(API) >= 1.26` capability instead of the Fedora package name, and its
`Release` is `0`. Once the spec lives in an OBS package, `osc build` replaces
the local `rpmbuild`.

### Gentoo

The ebuild is written for a local overlay, for example
`net-misc/redwire/redwire-0.1.1.ebuild`:

```sh
mkdir -p local/net-misc/redwire
cp packaging/gentoo/{redwire-0.1.1.ebuild,Manifest,metadata.xml} \
  local/net-misc/redwire/
cd local/net-misc/redwire
ebuild redwire-0.1.1.ebuild manifest   # only after the tag or ebuild changes
emerge --ask =net-misc/redwire-0.1.1
```

`Manifest` pins the distfile. The ebuild needs no network and no vendor tree,
and it runs `go test ./...` before installing.

### Nix

```sh
nix-build -E 'with import <nixpkgs> {}; callPackage ./packaging/nix { }'
./result/bin/redwire server -h
```

On this host `/nix` is root-owned and no daemon is running, so the verified
build used a private store:

```sh
nix-build --store /tmp/nixroot/store \
  -E 'with import (fetchTarball "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst") {}; callPackage ./packaging/nix { }'
```

### Arch

```sh
cd packaging/arch
makepkg -f
makepkg --printsrcinfo >.SRCINFO   # after any PKGBUILD edit
```

The PKGBUILD was already in the tree at 0.1.1 and is unchanged by this channel
set: same `pkgver`, same tag tarball, same SHA256 as every other recipe.

## What was verified

Verified on this host (Arch Linux, Go 1.27.4, dpkg 1.23.11, rpm 6.0.1, Nix
2.36.0):

- **Debian 0.1.1-1, amd64**: `build-deb.sh` checked the tag tarball SHA256 and
  built and tested the clean tarball (`internal/resp`, `internal/server`,
  `internal/store` all `ok`). `dpkg-deb -I` reports `redwire 0.1.1-1`,
  `amd64`, `Section: database`, MIT, the upstream homepage and the long
  description; `dpkg-deb -c` lists `/usr/bin/redwire` and the three
  `/usr/share/doc/redwire/` files. It was installed into an empty temporary
  dpkg root (`dpkg --root … -i`), which recorded
  `Status: install ok installed`, and `dpkg -L` lists the four payload files.
  The installed `/usr/bin/redwire server -h` exits 0, and a server started from
  the installed path on `127.0.0.1:16391` with `-snapshot` answered
  `PING`→`PONG`, `SET greeting hello`→`OK`, `GET greeting`→`"hello"`,
  `PEXPIRE`→`1`, `TTL`→`60`; `SIGTERM` shut it down and wrote a snapshot.
- **Fedora 0.1.1-1 and openSUSE 0.1.1-0, x86_64**: `rpmbuild -ba` completed
  for both, including `%check` (`go test ./...`: three packages `ok`).
  `rpm -qpi`/`rpm -qpl` show the expected metadata and payload:
  `/usr/bin/redwire`, the README and the licence.
  Both packages were unpacked with `rpm2cpio`; their `/usr/bin/redwire`
  binaries are byte-identical, and each one prints the server help.
- **Arch 0.1.1-1, x86_64**: `makepkg -f` built the package (no `--nodeps`
  needed); the archive contains `/usr/bin/redwire` and the licence, and the
  extracted binary prints the server help. `makepkg --printsrcinfo` reproduces
  `.SRCINFO` exactly.
- **Gentoo**: `bash -n` on the ebuild; the ebuild's compile, test and install
  commands were run against the tag tarball with `GOPROXY=off`, an empty
  `GOMODCACHE` and a fresh `GOCACHE`, producing a binary and three passing
  suites; `Manifest` size, SHA256 and BLAKE2B match the downloaded tarball.
- **Nix**: `buildGoModule` built `redwire-0.1.1` against nixpkgs-unstable
  (`27.05pre1133810.478c8314389e`) with the source and `vendorHash` above.
  `checkPhase` ran `go test ./...` and all three suites passed. The binary runs
  the server help and answered `PING`/`SET`/`GET` over a loopback socket.

## Not verified / pending

- Nothing has been submitted to Debian, Fedora, openSUSE, Gentoo, Nixpkgs or
  the AUR. No package is signed and no source package was uploaded.
- The Debian `dpkg-buildpackage`/debhelper path was not exercised because
  debhelper is not installed on this Arch host; the `Build-Depends` were not
  resolved, and only `build-deb.sh` was run. `lintian` and `sbuild` were not
  run.
- Both RPMs were built with `rpmbuild --nodeps` because Arch has no `golang`
  rpm to satisfy `BuildRequires`. `rpmlint`, `mock`, `osc build` and
  `obs-build` were not run.
- `rpm --root … -i` is not possible as an unprivileged user on this host
  (`error: Unable to change root directory: Operation not permitted`), so the
  RPM payloads were extracted and run rather than registered in a temporary
  rpm database.
- The Gentoo ebuild was not emerged: the host runs Arch with no Portage tree.
  No `pkgcheck` run.
- The Nix expression was built against the moving `nixpkgs-unstable` channel,
  not a pinned nixpkgs revision, and in a rootless store under `/tmp`; the
  result links that nixpkgs glibc, so it only runs where that closure exists.
- Only x86_64/amd64 artefacts were produced. The `~arm64` Gentoo keyword and
  the `Architecture: any` / `ExclusiveArch` coverage for other arches are
  untested.
- Only the `v0.1.1` tag was packaged.

## Release notes

- `v0.1.0` still builds `cmd/redisclone` and predates the `redwire` rename. Do
  not point packaging at it; `v0.1.1` is the first tag with `cmd/redwire`.
- The `v0.1.1` tarball predates the documentation rework, `README.ar.md`, the
  brand assets and this packaging tree. The recipes install only the files the
  tag contains (`README.md`, `LICENSE`, source); they do not reach into `main`.
- When the version changes, update in one commit: `PKGBUILD` `pkgver` and
  `sha256sums` plus `.SRCINFO`; `debian/changelog` and the `TARBALL_SHA256` in
  `debian/build-deb.sh`; `Version`, `Release`, `%changelog` and the hash comment
  in both specs; the ebuild filename, its hash comment and `Manifest`; `version`
  and both hashes in `packaging/nix/default.nix`; and this README.
