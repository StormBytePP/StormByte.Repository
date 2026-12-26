# Copyright 2026 David C. Manuelda a.k.a. StormByte
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Umbrella lockdown theme for Plymouth"
HOMEPAGE="https://github.com/StormBytePP/StormByte.Repository"
SRC_URI=""

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="x86 amd64"

RDEPEND="sys-boot/plymouth"

S="${WORKDIR}"

src_install() {
	insinto /usr/share/plymouth/themes/lockdown
	doins "${FILESDIR}"/*
}

pkg_postinst() {
	einfo "Plymouth theme installed as 'lockdown'"
	einfo "Enable it and rebuild the initramfs with one command:"
	einfo "  plymouth-set-default-theme -R lockdown"
}
