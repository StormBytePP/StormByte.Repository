# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit flag-o-matic gnuconfig libtool multilib toolchain-funcs

DESCRIPTION="GNU C++ standard library (libstdc++.so.6)"
HOMEPAGE="https://gcc.gnu.org/libstdc++/"
SRC_URI="
	mirror://gcc/snapshots/16-20261212/gcc-16-20261212.tar.xz
	https://distfiles.gentoo.org/pub/proj/toolchain/gcc/patches/gcc-16.2.0-patches-1.tar.xz
"
S="${WORKDIR}/gcc-16-20261212"

LICENSE="GPL-3+ LGPL-3+ || ( GPL-3+ libgcc libstdc++ gcc-runtime-library-exception-3.1 )"
SLOT="6"
KEYWORDS="~amd64"
IUSE="multilib"
RESTRICT="test"

# libstdc++ does not need gmp/mpfr/mpc or a private GCC. libgcc_s provides
# the unwind and helper routines. The system compiler (gcc or clang) is used.
BDEPEND="
	app-alternatives/yacc
	sys-devel/binutils:*
	>=sys-devel/flex-2.5.4
"
DEPEND="
	llvm-runtimes/libgcc
	virtual/libiconv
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

# Link tests and the final DSO must not pull an existing libstdc++ or libc++.
# libgcc_s is the only C++ runtime assumed to already be installed.
sb_wrap_cxx() {
	local real_cxx=$1
	local wrapper="${T}/cxx-wrappers/sb-cxx"
	local link_flags="-nostdlib++"

	if tc-is-clang; then
		link_flags+=" -rtlib=libgcc --unwindlib=libgcc"
	fi

	mkdir -p "${T}/cxx-wrappers" || die
	cat > "${wrapper}" <<-EOF || die
		#!/bin/sh
		compile_only=no
		for arg in "\$@"; do
			case "\${arg}" in
				-c|-E|-S|-M|-MM|-fsyntax-only)
					compile_only=yes
					;;
			esac
		done
		if [ "\${compile_only}" = yes ]; then
			exec ${real_cxx} "\$@"
		fi
		exec ${real_cxx} ${link_flags} "\$@"
	EOF
	chmod +x "${wrapper}" || die
	echo "${wrapper}"
}

src_configure() {
	tc-export CC AR NM RANLIB
	filter-flags '-stdlib=libc++' '-stdlib=libstdc++'

	local real_cxx gcc_ver
	real_cxx=$(type -P "$(tc-getCXX)") || die "C++ compiler not found"
	export CXX=$(sb_wrap_cxx "${real_cxx}")

	gcc_ver=$(<"${S}/gcc/BASE-VER") || die "cannot read gcc/BASE-VER"
	[[ -n ${gcc_ver} ]] || die "empty gcc/BASE-VER"

	mkdir -p "${WORKDIR}/build" || die
	cd "${WORKDIR}/build" || die

	# Dual ABI (default since GCC 5) keeps the SONAME at libstdc++.so.6.
	# --with-gxx-include-dir is required for a standalone libstdc++-v3
	# configure; the top-level GCC build normally passes it down.
	ECONF_SOURCE="${S}/libstdc++-v3" econf \
		--disable-libstdcxx-pch \
		--disable-nls \
		--enable-shared \
		--enable-static \
		--enable-threads=posix \
		--enable-libstdcxx-time=yes \
		--with-default-libstdcxx-abi=new \
		--with-gxx-include-dir="${EPREFIX}/usr/include/c++/${gcc_ver}" \
		$(use_enable multilib)
}

src_compile() {
	emake -C "${WORKDIR}/build"
}

src_install() {
	emake -C "${WORKDIR}/build" DESTDIR="${D}" install
	find "${D}" -name '*.la' -delete || die

	local versioned=() libdir sofile
	mapfile -d '' versioned < <(find "${ED}" -type f -name 'libstdc++.so.6.*' -print0)
	[[ ${#versioned[@]} -gt 0 ]] || die "libstdc++.so.6 was not produced"

	for sofile in "${versioned[@]}"; do
		libdir=${sofile%/*}
		if [[ ! -e ${libdir}/libstdc++.so.6 ]]; then
			dosym "${sofile##*/}" "${libdir#${ED}}/libstdc++.so.6"
		fi
		# Linker input. The build usually installs a linker script that
		# also pulls libstdc++_nonshared.a; only invent a symlink if absent.
		if [[ ! -e ${libdir}/libstdc++.so ]]; then
			dosym libstdc++.so.6 "${libdir#${ED}}/libstdc++.so"
		fi
	done

	local gcc_ver major
	gcc_ver=$(<"${S}/gcc/BASE-VER") || die
	major=${gcc_ver%%.*}
	if [[ -d ${ED}/usr/include/c++/${gcc_ver} && ${gcc_ver} != ${major} ]]; then
		dosym "${gcc_ver}" "/usr/include/c++/${major}"
	fi
	[[ -d ${ED}/usr/include/c++/${gcc_ver} ]] \
		|| die "C++ headers were not installed under /usr/include/c++/${gcc_ver}"
}
