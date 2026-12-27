# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit check-reqs git-r3 multilib toolchain-funcs xdg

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
# Spellcheck dictionaries are not listed here: app-text/hunspell already
# PDEPENDs app-dicts/myspell-* from the same global L10N.
LANGS=(
	ar bg ca cs cy da de el en-GB eo es eu fi fr ga gl he hr hu hy
	id is it ja kk ko lo lt nb nl nn oc pl pt pt-BR ro ru sk sl sq sv tr
	uk vi zh-CN zh-TW
)
# coinmp and pdfimport match the libreoffice ebuild. eot is on by default
# and uses the bundled copy: Gentoo's libeot reports 0.0.4, and pkg-config
# treats that as older than the engine's '>= 0.01'. cups, dbus and gtk
# cannot be toggled here: CPLinux passes --disable-gui, which forces those off.
IUSE="coinmp +eot +pdfimport"
for lang in "${LANGS[@]}"; do
	case ${lang} in
		en-GB|es) IUSE+=" +l10n_${lang}" ;;
		*) IUSE+=" l10n_${lang}" ;;
	esac
done
unset lang

# Makefile.fetch downloads the bundled engine libraries, and the browser
# bundle runs npm. Upstream does not publish a release tarball of either.
RESTRICT="network-sandbox"

CHECKREQS_DISK_BUILD="25G"
CHECKREQS_MEMORY="8G"

# coda-qt and the engine. Dictionaries come in through hunspell's PDEPEND.
# Versions below are the ones engine/configure.ac checks with pkg-config.
# Import filters, redland and xmlsec are not behind a USE flag: configure
# has no switch for them, and Gentoo's libreoffice depends on the same set.
RDEPEND="
	app-arch/xz-utils
	app-arch/zstd
	app-crypt/argon2:=
	app-text/hunspell:=
	>=app-text/libabw-0.1.0
	>=app-text/libebook-0.1
	app-text/libepubgen
	>=app-text/libetonyek-0.1
	app-text/libexttextcat:=
	app-text/liblangtag
	>=app-text/libmspub-0.1.0
	>=app-text/libmwaw-0.3.21
	>=app-text/libnumbertext-1.0.6
	>=app-text/libodfgen-0.1.0
	app-text/libqxp
	app-text/libstaroffice
	app-text/libwpd:0.10
	app-text/libwpg:0.3
	>=app-text/libwps-0.4
	app-text/mythes
	dev-db/sqlite:3
	dev-db/unixODBC
	dev-lang/python:=
	dev-libs/boost:=
	dev-libs/expat
	dev-libs/glib:2
	dev-libs/hyphen
	dev-libs/icu:=
	dev-libs/librevenge
	dev-libs/libxml2:=
	dev-libs/libxslt
	dev-libs/md4c
	dev-libs/nspr
	dev-libs/nss
	dev-libs/openssl:=
	>=dev-libs/redland-1.0.16
	dev-libs/zxcvbn-c
	>=dev-libs/xmlsec-1.2.35:=[nss]
	dev-qt/qtbase:6
	dev-qt/qtdeclarative:6
	dev-qt/qtpositioning:6
	dev-qt/qtwebchannel:6
	dev-qt/qtwebengine:6
	dev-qt/qtwebsockets:6
	media-fonts/noto
	media-gfx/graphite2
	media-libs/fontconfig
	>=media-libs/freetype-2.11.0:2
	>=media-libs/harfbuzz-8.3.1:=[graphite,icu]
	media-libs/lcms:2
	>=media-libs/libcdr-0.1.0
	>=media-libs/libfreehand-0.1.0
	media-libs/libjpeg-turbo:=
	media-libs/libpagemaker
	>=media-libs/libpng-1.4:0=
	>=media-libs/libvisio-0.1.0
	media-libs/libwebp:=
	media-libs/libzmf
	media-libs/openjpeg:=
	media-libs/tiff:=
	>=media-libs/zxing-cpp-2.3.0:=
	>=net-misc/curl-7.68.0
	sys-apps/dbus
	sys-libs/libcap
	sys-libs/pam
	virtual/zlib
	x11-themes/hicolor-icon-theme
	coinmp? ( sci-libs/coinor-mp )
"
DEPEND="${RDEPEND}"
BDEPEND="
	app-alternatives/cpio
	app-arch/unzip
	app-arch/zip
	dev-build/autoconf
	dev-build/automake
	dev-build/cmake
	dev-cpp/fast_float
	dev-build/libtool
	dev-lang/nasm
	dev-lang/perl
	dev-libs/libxml2
	dev-libs/libxslt
	dev-perl/Archive-Zip
	dev-python/lxml
	dev-python/polib
	dev-qt/qttools:6[linguist]
	dev-util/cppunit
	dev-util/gperf
	media-libs/glm
	net-libs/nodejs
	net-misc/curl
	sys-devel/bison
	sys-devel/flex
	sys-devel/gettext
	virtual/pkgconfig
"

collabora_langs() {
	# en-US is the untranslated source. It is not optional.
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
	# git-r3_checkout's third argument is the local-id, not a commit.
	# The commit is the fetch ref; EGIT_BRANCH is the ref that contains it,
	# so git-r3 does not try to fetch HEAD of a repo this size.
	EGIT_BRANCH=distro/collabora/co-26.04 \
		git-r3_fetch "https://gerrit.collaboraoffice.com/translations" \
			"${TRANSLATIONS_COMMIT}" \
			translations
	git-r3_checkout "https://gerrit.collaboraoffice.com/translations" \
		"${S}/engine/translations" \
		translations
}

src_prepare() {
	# clang/libc++ does not expose std::back_inserter without <iterator>,
	# nor std::vector/tuple from a transitive include. eapply is the EAPI 8
	# replacement for epatch. Not in PATCHES: a resumed build already has
	# the first one applied, and default would die trying to apply it again.
	local p
	for p in \
		"${FILESDIR}"/${P}-clang-iterator.patch \
		"${FILESDIR}"/${P}-clang-iterator-rest-a.patch \
		"${FILESDIR}"/${P}-clang-iterator-rest-b.patch \
		"${FILESDIR}"/${P}-clang-std-headers.patch \
		"${FILESDIR}"/${P}-clang-vector.patch \
		"${FILESDIR}"/${P}-openssl-x509-const.patch \
		"${FILESDIR}"/${P}-quarantine-trylock.patch
	do
		if patch -p1 --dry-run -R -s -i "${p}" >/dev/null 2>&1; then
			einfo "${p##*/} already applied"
		else
			eapply "${p}" || die "eapply ${p##*/} failed"
		fi
	done

	default
	# Upstream forces -lstdc++ so a C++17 POCO archive does not pull
	# server-only objects out of the C++20 archives. With libc++ that
	# has to be the libc++ runtime instead, or the link mixes stdlibs.
	if echo | $(tc-getCXX) -E -dM -x c++ - 2>/dev/null | grep -q _LIBCPP_VERSION; then
		sed -i -e 's/-lstdc++/-lc++/' qt/Makefile.am || die
	fi
	# The sqlite check sits inside the internal-Python branch and adds
	# SQLITE3 to BUILD_TYPE before looking at --with-system-sqlite3, so
	# the amalgamation is fetched anyway. Drop that line and run the
	# check on Linux whatever Python is used. The macro adds the
	# amalgamation only when the system library is not selected.
	sed -i -e '/sqlite3 for internal python/,/^fi$/{' \
		-e 's/-a \$enable_python = internal//' \
		-e '/BUILD_TYPE=.*SQLITE3/d' \
		-e '}' \
		engine/configure.ac || die
}

src_configure() {
	tc-export CC CXX
	# CPLinux-LOKit is the Linux desktop engine config (LOKit, no GTK
	# UI). Flags after --with-distro override the file.
	#
	# Not switched to system, on purpose:
	#   cairo, pixman  cairo-rgba rejects system cairo. pixman is linked
	#                  into that copy and has no --with-system-pixman.
	#   libffi, bzip2  built only for the internal Python, which we do not use
	#   libeot         Gentoo ships 0.0.4; pkg-config says that is < 0.01
	#   mdds           configure wants mdds-4.0; Gentoo has 3.0
	#   orcus          configure wants liborcus-0.22; Gentoo has 0.20
	#   abseil, dragonbox, frozen, libfixmath, afdko
	#                  no matching package, same ones Gentoo keeps bundled
	#   sane, java-websocket
	#                  optional features this build does not enable
	# Noto is not bundled. fontconfig finds media-fonts/noto. CJK faces
	# are media-fonts/noto-cjk, not pulled here: that package is the old
	# "Noto Sans CJK" family, not the "Noto Sans JP" names upstream ships.
	# Liberation, Carlito and the other metric fonts stay bundled.
	cd "${S}/engine" || die
	./autogen.sh \
		--with-distro=CPLinux-LOKit \
		--without-package-format \
		--disable-epm \
		--without-java \
		--disable-ccache \
		--disable-noto-font \
		--enable-python=system \
		--with-system-dicts \
		--without-myspell-dicts \
		--with-external-dict-dir="${EPREFIX}/usr/share/hunspell" \
		--with-external-hyph-dir="${EPREFIX}/usr/share/hyphen" \
		--with-external-thes-dir="${EPREFIX}/usr/share/mythes" \
		$(use_enable coinmp) \
		$(use_enable eot) \
		$(use_enable pdfimport) \
		$(use_with coinmp system-coinmp) \
		--without-system-libeot \
		--with-system-altlinuxhyph \
		--with-system-argon2 \
		--with-system-boost \
		--with-system-cppunit \
		--with-system-curl \
		--with-system-expat \
		--with-system-fast-float \
		--with-system-fontconfig \
		--with-system-freetype \
		--with-system-glm \
		--with-system-graphite \
		--with-system-harfbuzz \
		--with-system-hunspell \
		--with-system-icu \
		--with-system-jpeg \
		--with-system-lcms2 \
		--with-system-libabw \
		--with-system-libcdr \
		--with-system-libebook \
		--with-system-libepubgen \
		--with-system-libetonyek \
		--with-system-libexttextcat \
		--with-system-libfreehand \
		--with-system-liblangtag \
		--with-system-libmspub \
		--with-system-libmwaw \
		--with-system-libnumbertext \
		--with-system-odbc \
		--with-system-libodfgen \
		--with-system-libpagemaker \
		--with-system-libpng \
		--with-system-libqxp \
		--with-system-librevenge \
		--with-system-libstaroffice \
		--with-system-libtiff \
		--with-system-libvisio \
		--with-system-libwebp \
		--with-system-libwpd \
		--with-system-libwpg \
		--with-system-libwps \
		--with-system-libxml \
		--with-system-libzmf \
		--with-system-lzma \
		--with-system-md4c \
		--with-system-mythes \
		--with-system-nss \
		--with-system-openjpeg \
		--with-system-openssl \
		--with-system-redland \
		--with-system-sqlite3 \
		--with-system-xmlsec \
		--with-system-zlib \
		--with-system-zstd \
		--with-system-zxcvbn \
		--with-system-zxing \
		--with-lang="$(collabora_langs)" \
		--prefix="${EPREFIX}/usr" \
		|| die "engine autogen failed"
}

src_compile() {
	emake -C engine
	# configure of the Qt app wants the engine already built.
	# Gentoo keeps qtpaths in /usr/$(get_libdir)/qt6/bin. The script
	# only searches $PATH, /usr/lib/qt6/bin and the FreeBSD location.
	cd "${S}" || die
	export PATH="${EPREFIX}/usr/$(get_libdir)/qt6/bin:${PATH}"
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
