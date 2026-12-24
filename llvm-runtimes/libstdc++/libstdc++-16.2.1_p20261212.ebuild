# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit gnuconfig libtool toolchain-funcs

DESCRIPTION="GNU C++ standard library runtime"
HOMEPAGE="https://gcc.gnu.org/"
SRC_URI="
	mirror://gcc/snapshots/16-20261212/gcc-16-20261212.tar.xz
	https://distfiles.gentoo.org/pub/proj/toolchain/gcc/patches/gcc-16.2.0-patches-1.tar.xz
"
S="${WORKDIR}/gcc-16-20261212"

LICENSE="GPL-3+ LGPL-3+ || ( GPL-3+ libgcc libstdc++ gcc-runtime-library-exception-3.1 )"
SLOT="6"
KEYWORDS="~amd64"
RESTRICT="test"

BDEPEND="
	app-alternatives/yacc
	sys-devel/binutils:*
	>=sys-devel/flex-2.5.4
	llvm-core/clang:23
"
DEPEND="
	dev-libs/gmp:0=
	dev-libs/mpc:0=
	dev-libs/mpfr:0=
	llvm-runtimes/libgcc
	virtual/libiconv
	virtual/zlib:=
"
RDEPEND="
	llvm-runtimes/libgcc
	!sys-devel/gcc
"

src_prepare() {
	eapply "${WORKDIR}"/patch/*.patch
	default

	elibtoolize --portage --shallow --no-uclibc
	gnuconfig_update
	./contrib/gcc_update --touch >/dev/null || die
}

src_configure() {
	tc-export CC CXX
	tc-is-clang || die "The GCC compiler bootstrap must use Clang"

	econf \
		--disable-bootstrap \
		--disable-multilib \
		--disable-nls \
		--disable-libstdcxx-pch \
		--enable-languages=c++ \
		--with-system-zlib
}

src_compile() {
	local target_build="${S}/${CHOST}/libstdc++-v3"
	local target_compiler="${S}/host-${CHOST}/gcc"

	# Build only the configured C++ compiler, then use it for libstdc++.
	# Use system runtimes instead of building GCC's implicit target-library prerequisites.
	emake all-gcc

	emake \
		-o all-target-libgcc \
		-o all-target-libatomic \
		CC_FOR_TARGET="${target_compiler}/xgcc -B${target_compiler}/" \
		CXX_FOR_TARGET="${target_compiler}/xg++ -B${target_compiler}/" \
		RAW_CXX_FOR_TARGET="${target_compiler}/xg++ -B${target_compiler}/" \
		configure-target-libstdc++-v3

	emake -C "${target_build}"
}

src_install() {
	local staging="${T}/libstdc++-stage"
	local target_build="${S}/${CHOST}/libstdc++-v3"
	emake -C "${target_build}" DESTDIR="${staging}" install

	local library
	library=$(find "${staging}" -type f -name 'libstdc++.so.6.[0-9]*' -print -quit) ||
		die "Could not locate the versioned libstdc++ runtime"
	[[ -n ${library} ]] || die "Could not locate the versioned libstdc++ runtime"

	dolib.so "${library}"
	dosym "${library##*/}" "/usr/$(get_libdir)/libstdc++.so.6"
}
