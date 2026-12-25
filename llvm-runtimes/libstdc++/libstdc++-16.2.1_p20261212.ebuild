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
# binutils is required for ld.bfd: the GLIBCXX_* version map is only validated
# against GNU ld, and lld's version string makes configure disable it.
BDEPEND="
	app-alternatives/yon"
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

# -L must precede -lgcc_s. The symvers probe puts -lgcc_s in CFLAGS, which
# is expanded before LDFLAGS, so an -L appended to LDFLAGS arrives too late
# and the linker opens the system linker script instead of this ELF.
# -fuse-ld=bfd is last so it wins over an earlier -fuse-ld=lld. lld refuses
# to link libgcc_s.so.1.0 (undefined fmaxl/logbl, --no-allow-shlib-undefined);
# bfd accepts those undefined references in a shared library.
# link_extra is applied only when the driver is actually linking.
sb_wrap_driver() {
	local real=$1
	local name=$2
	local libdir=$3
	local extra=$4
	local link_extra=$5
	local wrapper="${T}/cxx-wrappers/${name}"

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
			exec ${real} ${extra} "\$@"
		fi
		exec ${real} -L${libdir} ${extra} ${link_extra} "\$@" -fuse-ld=bfd
	EOF
	chmod +x "${wrapper}" || die
	echo "${wrapper}"
}

# llvm-runtimes/libgcc installs libgcc_s.so as a GNU ld script
# (GROUP of libgcc_s.so.1.0 and libunwind). Link the real ELF instead.
sb_stage_libgcc_s() {
	local dir f elf= linkdir="${T}/libgcc-link"
	mkdir -p "${linkdir}" || die
	for dir in "${EPREFIX}/usr/$(get_libdir)" "${EPREFIX}/$(get_libdir)" \
		"${EPREFIX}/usr/lib" "${EPREFIX}/lib"; do
		for f in "${dir}"/libgcc_s.so.1.[0-9]* "${dir}"/libgcc_s.so.1; do
			[[ -f ${f} ]] || continue
			elf=${f}
			break
		done
		[[ -n ${elf} ]] && break
	done
	[[ -n ${elf} ]] || die "libgcc_s ELF not found (expected libgcc_s.so.1.0 from llvm-runtimes/libgcc)"
	ln -sfn "${elf}" "${linkdir}/libgcc_s.so" || die
	einfo "-lgcc_s -> ${elf}"
	echo "${linkdir}"
}

src_configure() {
	tc-export CC AR NM RANLIB
	filter-flags '-stdlib=libc++' '-stdlib=libstdc++'
	# GNU symbol versioning is only validated against ld.bfd. lld's version
	# string makes configure disable it.
	tc-ld-force-bfd
	tc-ld-is-bfd || die "ld.bfd is required to version libstdc++ (sys-devel/binutils)"
	# tc-ld-force-bfd also appends -fuse-ld=bfd to CFLAGS. The visibility
	# probe compiles with -Werror, and Clang rejects that unused driver flag.
	# filter-flags() also rewrites LDFLAGS, which would drop -fuse-ld=bfd
	# and send the libgcc_s probe back to lld.
	_filter-var CFLAGS '-fuse-ld=bfd'
	_filter-var CXXFLAGS '-fuse-ld=bfd'

	local real_cc real_cxx gcc_ver libgcc_dir cxx_extra=
	libgcc_dir=$(sb_stage_libgcc_s) || die
	real_cc=$(type -P "$(tc-getCC)") || die "C compiler not found"
	real_cxx=$(type -P "$(tc-getCXX)") || die "C++ compiler not found"
	if tc-is-clang; then
		cxx_extra="-nostdinc++ -Wno-init-priority-reserved"
	else
		cxx_extra="-nostdinc++"
	fi
	export CC=$(sb_wrap_driver "${real_cc}" sb-cc "${libgcc_dir}")
	export CXX=$(sb_wrap_driver "${real_cxx}" sb-cxx "${libgcc_dir}" "${cxx_extra}" "-nostdlib++")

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
