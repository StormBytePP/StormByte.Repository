# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit xdg

MY_TAG="cp-26.04.6-3"

DESCRIPTION="Collabora Office desktop (Qt6), the LibreOffice-based suite"
HOMEPAGE="https://www.collaboraoffice.com/collabora-office/"
SRC_URI="https://github.com/Rash419/collabora-office-asset/releases/download/${MY_TAG}/collabora-office-${MY_TAG}-x86_64.tar.zst"
S="${WORKDIR}"

# Engine is MPL-2.0. The desktop entry also carries Apache-2.0 bits.
LICENSE="MPL-2.0 Apache-2.0"
SLOT="0"
KEYWORDS="-* ~amd64"

# Prebuilt on Arch from the co-26.04 monorepo (tag cp-26.04.6-3,
# --enable-qtapp --disable-server). Collabora itself only publishes
# Flatpak and Snap for this desktop app. coda-qt is the desktop binary;
# it talks to a private coolwsd, it is not the web suite.
RESTRICT="strip"
QA_PREBUILT="*"
QA_FLAGS_IGNORED=".*"

# coda-qt is linked to libstdc++ and libgcc_s. A clang-only system still
# needs those runtimes. The engine also dlopens nss, nspr and mpdecimal.
RDEPEND="
	=app-office/collabora-office-l10n-${PV}
	dev-libs/expat
	dev-libs/mpdecimal
	dev-libs/nspr
	dev-libs/nss
	dev-qt/qtbase:6
	dev-qt/qtdeclarative:6
	dev-qt/qtpositioning:6
	dev-qt/qtwebchannel:6
	dev-qt/qtwebengine:6
	dev-qt/qtwebsockets:6
	media-libs/fontconfig
	media-libs/libpng
	net-print/cups
	sys-apps/dbus
	sys-apps/util-linux
	sys-devel/gcc
	sys-libs/zlib
	x11-themes/hicolor-icon-theme
"
BDEPEND="app-arch/zstd"

# Spellcheck dictionaries are not in this payload (only a few wordbooks).
# Install app-text/hunspell and app-dicts/myspell-<lang> for that.

src_install() {
	cp -a usr "${ED}" || die

	# Owned by collabora-office-l10n.
	rm -rf "${ED}/usr/share/coda-qt/translations" || die
	rm -rf "${ED}/usr/share/coolwsd/browser/dist/l10n" || die
	rm -f \
		"${ED}/usr/share/coolwsd/browser/dist/l10n-all.js" \
		"${ED}/usr/share/coolwsd/browser/dist/l10n-settings.js" \
		"${ED}/usr/share/coolwsd/browser/dist/.l10n-maps.stamp" \
		"${ED}/usr/share/coolwsd/browser/dist/.uno-l10n-generated.stamp" || die
}
