# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

MY_TAG="cp-26.04.6-3"

DESCRIPTION="UI translations for Collabora Office desktop"
HOMEPAGE="https://www.collaboraoffice.com/collabora-office/"
SRC_URI="https://github.com/Rash419/collabora-office-asset/releases/download/${MY_TAG}/collabora-office-${MY_TAG}-x86_64.tar.zst"
S="${WORKDIR}"

LICENSE="MPL-2.0"
SLOT="0"
KEYWORDS="-* ~amd64"

# Not a per-language split. This desktop build has no LibreOffice langpacks
# (the engine registry only ships en-US). Every other UI language is inside
# l10n-all.js, plus the small Qt .qm files for the native dialogs.
RESTRICT="strip"
QA_PREBUILT="*"

BDEPEND="app-arch/zstd"

src_install() {
	insinto /usr/share/coda-qt
	doins -r usr/share/coda-qt/translations

	insinto /usr/share/coolwsd/browser/dist
	doins -r usr/share/coolwsd/browser/dist/l10n
	doins \
		usr/share/coolwsd/browser/dist/l10n-all.js \
		usr/share/coolwsd/browser/dist/l10n-settings.js

	# doins skips dotfiles; the app stamps live next to the bundle.
	insinto /usr/share/coolwsd/browser/dist
	newins usr/share/coolwsd/browser/dist/.l10n-maps.stamp .l10n-maps.stamp
	newins usr/share/coolwsd/browser/dist/.uno-l10n-generated.stamp .uno-l10n-generated.stamp
}
