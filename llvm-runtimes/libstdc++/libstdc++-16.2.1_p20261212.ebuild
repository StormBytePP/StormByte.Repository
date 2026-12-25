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

	# A full GCC build symlinks this from gthr-posix.h. The standalone
	# libstdc++ configure test includes it directly from the source tree.
	if [[ ! -e ${S}/libgcc/gthr-default.h ]]; then
		ln -s gthr-posix.h "${S}/libgcc/gthr-default.h" || die
	fi
}

# The driver must not see the installed libc++ (or a previous libstdc++).
# -rtlib=libgcc is intentionally not passed: Clang only accepts it when it
# has found a GCC installation, and this package is built without one.
sb_wrap_cxx() {
	local real_cxx=$1
	local wrapper="${T}/cxx-wrappers/sb-cxx"
	local extra=

	# Priorities <= 100 are reserved. libstdc++ uses 90 for ios_base::Init
	# and Clang 23 turns that into a hard error.
	if tc-is-clang; then
		extra="-Wno-init-priority-reserved"
	fi

	mkdir -p "${T}/cxx-wrappers" || die
	cat > "${wrapper}" <<-EOF || die
		#!/bin/sh
		multi_os=
		compile_only=no
		for arg in "\$@"; do
			case "\${arg}" in
				-print-multi-os-directory|-print-multi-directory)
					multi_os=yes
					;;
				-m32)
					multi_os_value=../lib32
					;;
				-mx32)
					multi_os_value=../libx32
					;;
				-c|-E|-S|-M|-MM|-fsyntax-only)
					compile_only=yes
					;;
			esac
		done
		if [ "\${multi_os}" = yes ]; then
			printf '%s\n' "\${multi_os_value:-.}"
			exit 0
		fi
		if [ "\${compile_only}" = yes ]; then
			exec ${real_cxx} -nostdinc++ ${extra} "\$@"
		fi
		exec ${real_cxx} -nostdinc++ -nostdlib++ ${extra} "\$@"
	EOF
	chmod +x "${wrapper}" || die
	echo "${wrapper}"
}

# libstdc++ parses "ld --version" as a GNU ld version and refuses symbol
# versioning when that number is below 2.14. lld prints a version that
# awk reduces to 0, and its --help text does not contain "z relro".
# The real links still go through the compiler driver.
sb_wrap_ld() {
	local real_ld=$1
	local wrapper="${T}/cxx-wrappers/sb-ld"

	cat > "${wrapper}" <<-EOF || die
		#!/bin/sh
		for arg in "\$@"; do
			case "\${arg}" in
				--version)
					echo "GNU ld (Gentoo) 2.43.0"
					exit 0
					;;
			esac
		done
		if [ "\$1" = -v ]; then
			echo "GNU ld (Gentoo) 2.43.0"
			echo "  -z relro"
			for arg in "\$@"; do
				[ "\${arg}" = --help ] && exit 0
			done
		fi
		exec ${real_ld} "\$@"
	EOF
	chmod +x "${wrapper}" || die
	echo "${wrapper}"
}

# -lgcc_s needs a linker script or libgcc_s.so, not only libgcc_s.so.1.
sb_ensure_libgcc_s() {
	local cc dir f linkdir="${T}/libgcc-link"
	cc=$(type -P "$(tc-getCC)") || die "C compiler not found"
	if echo 'int main(void){return 0;}' | "${cc}" -x c -o "${T}/libgcc-check" - -lgcc_s >/dev/null 2>&1; then
		rm -f "${T}/libgcc-check"
		return 0
	fi

	mkdir -p "${linkdir}" || die
	for dir in "${EPREFIX}/usr/$(get_libdir)" "${EPREFIX}/$(get_libdir)" \
		"${EPREFIX}/usr/lib" "${EPREFIX}/lib"; do
		for f in "${dir}"/libgcc_s.so*; do
			[[ -e ${f} ]] || continue
			ln -sfn "${f}" "${linkdir}/libgcc_s.so" || die
			append-ldflags -L"${linkdir}"
			einfo "linking -lgcc_s via ${f}"
			return 0
		done
	done
	die "libgcc_s not found; llvm-runtimes/libgcc must install libgcc_s.so.1"
}

src_configure() {
	tc-export CC AR NM RANLIB
	filter-flags '-stdlib=libc++' '-stdlib=libstdc++'
	sb_ensure_libgcc_s

	local real_cxx real_ld gcc_ver
	real_cxx=$(type -P "$(tc-getCXX)") || die "C++ compiler not found"
	export CXX=$(sb_wrap_cxx "${real_cxx}")
	real_ld=$(type -P "${LD:-ld.lld}") || real_ld=$(type -P ld) || die "linker not found"
	export LD=$(sb_wrap_ld "${real_ld}")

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
		--enable-symvers=gnu \
		--enable-libstdcxx-time=yes \
		--with-default-libstdcxx-abi=new \
		--with-gxx-include-dir="${EPREFIX}/usr/include/c++/${gcc_ver}" \
		$(use_enable multilib)

	grep -q 'define _GLIBCXX_SYMVER_GNU 1' config.h \
		|| die "GNU symbol versioning was not enabled (libstdc++.so.6 would lack GLIBCXX_* versions)"
	grep -q 'define _GLIBCXX_HAS_GTHREADS 1' config.h \
		|| die "gthreads were not detected; std::thread would be unavailable"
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
