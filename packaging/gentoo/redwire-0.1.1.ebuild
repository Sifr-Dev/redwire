EAPI=8

# Upstream tag tarball. The hash is the SHA256 of that tarball, not of a tree
# unpacked from it:
#   SHA256 (redwire-0.1.1.tar.gz) = fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b
DESCRIPTION="Bounded RESP2 key-value server and command line client"
HOMEPAGE="https://github.com/Sifr-Dev/redwire"
SRC_URI="https://github.com/Sifr-Dev/redwire/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

S="${WORKDIR}/redwire-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE=""

# go.mod declares go 1.26.3.
BDEPEND=">=dev-lang/go-1.26"

# redwire imports only the standard library, so no vendor tree is needed and
# the build stays offline and reproducible.
export GOTOOLCHAIN=local
export GOFLAGS="-mod=mod -buildvcs=false"
export CGO_ENABLED=0

src_compile() {
	go build -trimpath -o bin/redwire ./cmd/redwire || die
}

src_test() {
	go test ./... || die
}

src_install() {
	dobin bin/redwire
	dodoc README.md LICENSE
}
