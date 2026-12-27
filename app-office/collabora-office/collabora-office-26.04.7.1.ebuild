# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit check-reqs git-r3 toolchain-funcs xdg

DESCRIPTION="Collabora Office desktop (Qt6) built from the LibreOffice engine"
HOMEPAGE="https://www.collaboraoffice.com/collabora-office/"
EGIT_REPO_URI="https://github.com/CollaboraOnline/online.mirror.git"
EGIT_BRANCH="distro/collabora/co-26.04"
EGIT_COMMIT="50565d949e32c5df4473b49c7df85958484e3c1f"
TRANSLATIONS_COMMIT="17fb3698d5e86169d44076f7a992c572f8f780f1"

# Engine is MPL-2.0. Bundled copies pulled by the engine build add more.
LICENSE="MPL-2.0"
SLOT="0"
KEYWORDS="~amd64"

# Same list as engine/distro-configs/Langs.conf, minus en-US. The engine
# always builds en-US as the fallback strings. es and en-GB default on;
# every other language is a long extra pass over the .po files.
LANGS=(
	ar bg ca cs cy da de el en-GB eo es eu fi fr ga gl he hr hu hy
	id is it ja kk ko lo lt nb nl nn oc pl pt pt-BR ro ru sk sl sq sv tr
	uk vi zh-CN zh-TW
)
IUSE=""
for lang in "${LANGS[@]}"; do
	case ${lang} in
		en-GB|es) IUSE+=" +l10n_${lang}" ;;
		*) IUSE+=" l10n_${lang}" ;;
	esac
done
unset lang
# Dictionary only. The UI strings are compiled either way, so this must
# not be REQUIRED_USE: a profile L10N list turns every other l10n_* off.
IUSE+=" +l10n_en-US"

# Makefile.fetch downloads the bundled engine libraries, and the browser
# bundle runs npm. Upstream does not publish a release tarball of either.
RESTRICT="network-sandbox"

CHECKREQS_DISK_BUILD="25G"
CHECKREQS_MEMORY="8G"

# Gentoo name for each l10n_* that has a hunspell dictionary. The myspell
# packages install spell, hyphen and thesaurus files. Nothing packaged for
# ar, eu, fi (voikko, not hunspell), hy, ja, ko, lo, oc, vi, zh-CN, zh-TW.
declare -A COLLABORA_DICTS=(
	[bg]=myspell-bg
	[ca]=myspell-ca
	[cs]=myspell-cs
	[cy]=myspell-cy
	[da]=myspell-da
	[de]=myspell-de
	[el]=myspell-el
	[en-GB]="myspell-en[l10n_en-GB]"
	[en-US]="myspell-en[l10n_en-US]"
	[eo]=myspell-eo
	[es]=myspell-es
	[fr]=myspell-fr
	[ga]=myspell-ga
	[gl]=myspell-gl
	[he]=myspell-he
	[hr]=myspell-hr
	[hu]=myspell-hu
	[id]=myspell-id
	[is]=myspell-is
	[it]=myspell-it
	[kk]=myspell-kk
	[lt]=myspell-lt
	[nb]=myspell-nb
	[nl]=myspell-nl
	[nn]=myspell-nn
	[pl]=myspell-pl
	[pt]=myspell-pt
	[pt-BR]=myspell-pt-br
	[ro]=myspell-ro
	[ru]=myspell-ru
	[sk]=myspell-sk
	[sl]=myspell-sl
	[sq]=myspell-sq
	[sv]=myspell-sv
	[tr]=myspell-tr
	[uk]=myspell-uk
)
DICT_RDEPEND=""
for lang in "${!COLLABORA_DICTS[@]}"; do
	DICT_RDEPEND+=" l10n_${lang}? ( app-dicts/${COLLABORA_DICTS[${lang}]} )"
done
unset lang

# coda-qt and the engine. Dictionaries come from app-dicts/myspell-*.
RDEPEND="
	app-arch/zstd
	app-text/hunspell:=
	app-text/mythes
	dev-libs/hyphen
	dev-libs/nspr
	dev-libs/nss
	dev-libs/openssl:=
	dev-qt/qtbase:6
	dev-qt/qtdeclarative:6
	dev-qt/qtpositioning:6
	dev-qt/qtwebchannel:6
	dev-qt/qtwebengine:6
	dev-qt/qtwebsockets:6
	media-libs/fontconfig
	media-libs/libpng
	sys-apps/dbus
	sys-libs/libcap
	sys-libs/pam
	virtual/zlib
	x11-themes/hicolor-icon-theme
	${DICT_RDEPEND}
"
DEPEND="${RDEPEND}"
BDEPEND="
	app-alternatives/cpio
	app-arch/unzip
	app-arch/zip
	dev-build/autoconf
	dev-build/automake
	dev-build/cmake
	dev-build/libtool
	dev-lang/nasm
	dev-lang/perl
	dev-libs/libxml2
	dev-libs/libxslt
	dev-perl/Archive-Zip
	dev-python/lxml
	dev-python/polib
	dev-qt/qttools:6
	dev-util/cppunit
	dev-util/gperf
	net-libs/nodejs
	net-misc/curl
	sys-devel/bison
	sys-devel/flex
	sys-devel/gettext
	virtual/pkgconfig
"

collabora_langs() {
	# en-US is the untranslated source. It is not optional, and it does
	# not follow l10n_en-US: that flag only selects the dictionary.
	local lang selected=(en-US)
	for lang in "${LANGS[@]}"; do
		use "l10n_${lang}" && selected+=("${lang}")
	done
	printf '%s' "${selected[*]}"
}

pkg_pretend() {
	check-reqs_pkg_pretend
}

pkg_setup() {
	check-reqs_pkg_setup
}

src_unpack() {
	git-r3_src_unpack
	# .po files are a separate gerrit repo, gitignored in the monorepo.
	# --with-lang reads them from engine/translations.
	git-r3_fetch "https://gerrit.collaboraoffice.com/translations" \
		"refs/heads/distro/collabora/co-26.04"
	git-r3_checkout "https://gerrit.collaboraoffice.com/translations" \
		"${S}/engine/translations" "${TRANSLATIONS_COMMIT}"
}

src_prepare() {
	default
	# Upstream forces -lstdc++ so a C++17 POCO archive does not pull
	# server-only objects out of the C++20 archives. With libc++ that
	# has to be the libc++ runtime instead, or the link mixes stdlibs.
	if echo | $(tc-getCXX) -E -dM -x c++ - 2>/dev/null | grep -q _LIBCPP_VERSION; then
		sed -i -e 's/-lstdc++/-lc++/' qt/Makefile.am || die
	fi
}

src_configure() {
	tc-export CC CXX
	# CPLinux-LOKit is the Linux desktop engine config (LOKit, no GTK
	# UI). Flags after --with-distro override the file, including the
	# language list and the bundled dictionaries.
	cd "${S}/engine" || die
	./autogen.sh \
		--with-distro=CPLinux-LOKit \
		--without-package-format \
		--disable-epm \
		--with-system-nss \
		--without-java \
		--disable-ccache \
		--with-system-dicts \
		--without-myspell-dicts \
		--with-external-dict-dir="${EPREFIX}/usr/share/hunspell" \
		--with-external-hyph-dir="${EPREFIX}/usr/share/hyphen" \
		--with-external-thes-dir="${EPREFIX}/usr/share/mythes" \
		--with-lang="$(collabora_langs)" \
		--prefix="${EPREFIX}/usr" \
		|| die "engine autogen failed"
}

src_compile() {
	emake -C engine
	# configure of the Qt app wants the engine already built.
	cd "${S}" || die
	./autogen.sh || die "autogen failed"
	econf \
		--enable-qtapp \
		--disable-server \
		--disable-tests \
		--disable-cypress \
		--disable-werror \
		--with-lo-path="${EPREFIX}/usr/lib/collaboraoffice" \
		--with-lokit-path="${S}/engine/include" \
		--with-vendor="Collabora Productivity Limited" \
		--with-app-name="Collabora Office"
	emake
}

src_install() {
	emake DESTDIR="${D}" install
	# instdir is the relocatable engine tree (program/ + share/).
	# coda-qt looks for it at the --with-lo-path given above.
	[[ -x ${S}/engine/instdir/program/soffice ]] \
		|| die "engine instdir was not produced"
	dodir /usr/lib/collaboraoffice
	cp -a "${S}/engine/instdir/." "${ED}/usr/lib/collaboraoffice/" || die
}
