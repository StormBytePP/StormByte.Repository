# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=7

inherit toolchain-funcs

DESCRIPTION="X11-based passphrase dialog for use with OpenSSH"
HOMEPAGE="https://github.com/sigmavirus24/x11-ssh-askpass"
SRC_URI="https://github.com/sigmavirus24/${PN}/archive/${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="HPND"
SLOT="0"
KEYWORDS="~alpha amd64 ~arm arm64 ppc ~ppc64 ~riscv ~sparc x86"
IUSE=""

RDEPEND="virtual/ssh
	x11-libs/libICE
	x11-libs/libSM
	x11-libs/libX11
	x11-libs/libXt"
DEPEND="${RDEPEND}"

src_configure() {
	econf --libexecdir=/usr/"$(get_libdir)"/misc \
		--disable-installing-app-defaults
}

src_compile() {
	# Same transform the Imakefile used to build the embedded defaults.
	sed -n '/^[^!]/s/.*/"&",/p' SshAskpass-default.ad > SshAskpass_ad.h || die
	sed -e 's#@NAME@#x11-ssh-askpass#g' \
		-e 's#@VERSION@#1.2.4.1#g' \
		-e 's#@DATE@#September 17, 2001#g' \
		x11-ssh-askpass.man.in > x11-ssh-askpass.man || die
	"$(tc-getCC)" ${CFLAGS} ${CPPFLAGS} ${LDFLAGS} \
		-o x11-ssh-askpass \
		drawing.c dynlist.c resources.c x11-ssh-askpass.c \
		-lXt -lX11 -lSM -lICE || die
}

src_install() {
	exeinto /usr/"$(get_libdir)"/misc
	doexe x11-ssh-askpass
	dosym x11-ssh-askpass /usr/"$(get_libdir)"/misc/ssh-askpass
	newman x11-ssh-askpass.man x11-ssh-askpass.1
	dosym ../"$(get_libdir)"/misc/x11-ssh-askpass /usr/bin/x11-ssh-askpass
}
