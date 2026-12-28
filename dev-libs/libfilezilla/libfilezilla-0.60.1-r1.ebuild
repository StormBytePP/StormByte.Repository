# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit autotools flag-o-matic

DESCRIPTION="C++ library offering some basic functionality for platform-independent programs"
HOMEPAGE="https://lib.filezilla-project.org/"
# Broken URL behind CDN
# https://lib.filezilla-project.org/download.php
SRC_URI="https://dev.gentoo.org/~dlan/distfiles/${PN}/${PN}-0.60.1.tar.xz"
S="${WORKDIR}/${PN}-0.60.1"

LICENSE="GPL-2+"
SLOT="0/63" # libfilezilla.so version
KEYWORDS="~amd64 ~arm ~arm64 ~ppc ~ppc64 ~riscv ~x86"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="
	dev-libs/nettle:0=
	>=net-libs/gnutls-3.5.7:=
	virtual/libcrypt:=
"
DEPEND="${RDEPEND}"
BDEPEND="
	virtual/pkgconfig
	test? ( dev-util/cppunit )
"

PATCHES=(
	"${FILESDIR}"/${PN}-0.37.1-pthread.patch
	"${FILESDIR}"/${PN}-0.51.1-musl.patch
)

src_prepare() {
	default
	# we patch configure.ac
	eautoreconf
}

src_configure() {
	if use ppc || use arm || use hppa; then
		# bug 727652
		append-libs -latomic
	fi

	econf --disable-static
}

src_install() {
	default
	find "${ED}" -type f -name "*.la" -delete || die
}
