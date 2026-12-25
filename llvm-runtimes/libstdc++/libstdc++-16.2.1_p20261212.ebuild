# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit gnuconfig libtool multilib toolchain-funcs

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

	# The declaration in c++config uses the GNU attribute. Clang rejects
	# a later [[noreturn]] that was not on that first declaration.
	sed -i 's/\[\[__noreturn__\]\]/__attribute__((__noreturn__))/' \
		libstdc++-v3/src/c++11/assert_fail.cc || die

	# GCC's name for the rdseed intrinsic. Clang spells the same instruction
	# __builtin_ia32_rdseed32_step.
	sed -i '/^#if USE_RDSEED$/a#ifdef __clang__\n#define __builtin_ia32_rdseed_si_step __builtin_ia32_rdseed32_step\n#endif' \
		libstdc++-v3/src/c++11/random.cc || die
	grep -q '__builtin_ia32_rdseed32_step' libstdc++-v3/src/c++11/random.cc \
		|| die "failed to alias the rdseed builtin"

	# SSO basic_string::data() is noexcept. The COW one is noexcept(false)
	# because unsharing can throw. string-inst.cc is compiled both ways and
	# Clang requires the explicit instantiation to match.
	sed -i \
		-e 's|template char\* basic_string<char>::data() noexcept;|#if _GLIBCXX_USE_CXX11_ABI\n&\n#else\ntemplate char* basic_string<char>::data() noexcept(false);\n#endif|' \
		-e 's|template wchar_t\* basic_string<wchar_t>::data() noexcept;|#if _GLIBCXX_USE_CXX11_ABI\n&\n#else\ntemplate wchar_t* basic_string<wchar_t>::data() noexcept(false);\n#endif|' \
		libstdc++-v3/src/c++17/string-inst.cc || die
	grep -q 'data() noexcept(false)' libstdc++-v3/src/c++17/string-inst.cc \
		|| die "failed to adjust COW string::data() exception spec"

	# Clang cannot constant-evaluate the libm builtins wrapped here, and
	# -Winvalid-constexpr is an error by default. The pop keeps this from
	# applying to code that includes the header.
	local cmath=libstdc++-v3/include/c_global/cmath
	grep -q '^#define _GLIBCXX_CMATH 1$' "${cmath}" \
		|| die "unexpected <cmath> header"
	grep -q '^} // extern "C++"$' "${cmath}" \
		|| die "unexpected <cmath> trailer"
	sed -i \
		-e '/^#define _GLIBCXX_CMATH 1$/a#ifdef __clang__\n# pragma clang diagnostic push\n# pragma clang diagnostic ignored "-Winvalid-constexpr"\n#endif' \
		-e '/^} \/\/ extern "C++"$/a#ifdef __clang__\n# pragma clang diagnostic pop\n#endif' \
		"${cmath}" || die

	# contract26.cc is the GCC C++26 contracts runtime. It is compiled with
	# -fcontracts, which Clang does not implement, and the source itself
	# errors out unless that mode defined __cpp_lib_contracts. The object is
	# only linked into libstdc++exp, not libstdc++.so.6.
	if tc-is-clang; then
		cat > libstdc++-v3/src/experimental/contract26.cc <<-EOF || die
			// Clang has no -fcontracts. The violation handler is not built.
		EOF
		sed -i 's/ -fcontracts//' \
			libstdc++-v3/src/experimental/Makefile.in \
			libstdc++-v3/src/experimental/Makefile.am || die
		grep -q fcontracts libstdc++-v3/src/experimental/Makefile.in \
			&& die "failed to drop -fcontracts"
	fi
}

# -L must precede -lgcc_s. The symvers probe puts -lgcc_s in CFLAGS, which
# is expanded before LDFLAGS, so an -L appended to LDFLAGS arrives too late
# and the linker opens the system linker script instead of this ELF.
# binutils 2.47 defaults to --no-allow-shlib-undefined. llvm-runtimes/libgcc
# ships libgcc_s.so.1.0 with undefined fmaxl/logbl, so both lld and ld.bfd
# reject the probe unless that check is relaxed. Link only.
# -gno-as-loc-support is added by the libstdc++ Makefile for one assembly
# rewrite. It is a gcc option; clang treats it as an unknown argument.
# Shared libraries get -lgcc_s. Clang's -rtlib=compiler-rt does not put those
# builtins into a DSO, and the static ones are hidden, so lld will not use
# them to satisfy __udivti3 in libstdc++.so. Executables must not get it:
# libgcc_s.so.1.0 leaves fmaxl/logbl undefined, and a test program that
# NEEDs it then refuses to start.
sb_wrap_driver() {
	local real=$1
	local name=$2
	local libdir=$3
	local extra=$4
	local link_extra=$5
	local wrapper="${T}/cxx-wrappers/${name}"

	mkdir -p "${T}/cxx-wrappers" || die
	cat > "${wrapper}" <<-EOF || die
		#!/bin/bash
		multi_os=
		compile_only=no
		shared=no
		args=()
		for arg in "\$@"; do
			case "\${arg}" in
				-gno-as-loc-support)
					continue
					;;
				-shared|-Wl,-shared)
					shared=yes
					;;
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
			args+=("\${arg}")
		done
		if [ "\${multi_os}" = yes ]; then
			printf '%s\n' "\${multi_os_value:-.}"
			exit 0
		fi
		if [ "\${compile_only}" = yes ]; then
			exec ${real} ${extra} "\${args[@]}"
		fi
		gcc_s=
		if [ "\${shared}" = yes ]; then
			gcc_s="-Wl,--no-as-needed -lgcc_s -Wl,--as-needed"
		fi
		exec ${real} -L${libdir} ${extra} ${link_extra} "\${args[@]}" \${gcc_s} -Wl,--allow-shlib-undefined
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
	# GNU symbol versioning is only validated against ld.bfd. lld's version
	# string makes configure disable it. tc-ld-force-bfd also appends
	# -fuse-ld=bfd to CFLAGS and CXXFLAGS; leave those alone. LDFLAGS keeps
	# the flag, which is what the symvers probe actually links with.
	local saved_cflags=${CFLAGS-} saved_cxxflags=${CXXFLAGS-}
	tc-ld-force-bfd
	CFLAGS=${saved_cflags}
	CXXFLAGS=${saved_cxxflags}
	export CFLAGS CXXFLAGS
	tc-ld-is-bfd || die "ld.bfd is required to version libstdc++ (sys-devel/binutils)"

	local real_cc real_cxx gcc_ver libgcc_dir cxx_extra=
	libgcc_dir=$(sb_stage_libgcc_s) || die
	real_cc=$(type -P "$(tc-getCC)") || die "C compiler not found"
	real_cxx=$(type -P "$(tc-getCXX)") || die "C++ compiler not found"
	if tc-is-clang; then
		cxx_extra="-nostdinc++ -Wno-init-priority-reserved -Wno-invalid-constexpr"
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
		# Hidden compiler-rt builtins cannot satisfy this at consumer link time.
		if readelf -W --dyn-syms "${sofile}" \
			| awk '$7 == "UND" && $8 == "__udivti3" { found=1 } END { exit !found }'
		then
			die "${sofile} references __udivti3 but is not linked against libgcc_s"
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

	# Clang looks up /usr/include/c++/<version> from a GCC install directory,
	# and it ignores --gcc-install-dir unless crtbegin.o exists there. The
	# object is only a marker: gentoo-runtimes.cfg selects compiler-rt.
	[[ -f ${ED}/usr/include/c++/${gcc_ver}/${CHOST}/bits/c++config.h ]] \
		|| die "missing ${CHOST} c++config.h"
	local gcc_rel=/usr/lib/gcc/${CHOST}/${gcc_ver} abi
	dodir "${gcc_rel}"
	touch "${ED}${gcc_rel}/crtbegin.o" || die
	for abi in 32 x32; do
		if [[ -f ${ED}/usr/include/c++/${gcc_ver}/${CHOST}/${abi}/bits/c++config.h ]]; then
			dodir "${gcc_rel}/${abi}"
			touch "${ED}${gcc_rel}/${abi}/crtbegin.o" || die
		fi
	done

	insinto /etc/clang
	newins - gentoo-libstdcxx-install.cfg <<-EOF
		# Maintained by llvm-runtimes/libstdc++.
		# gentoo-common.cfg includes this file. That include is dropped if
		# clang-common is reinstalled; re-emerge this package to restore it.
		--gcc-install-dir=${EPREFIX}${gcc_rel}
	EOF
}

# gentoo-common.cfg is the file that @includes the other clang configs.
# gentoo-gcc-install.cfg is owned by gcc-config and is not modified.
sb_clang_common_cfg() {
	echo "${EROOT}/etc/clang/gentoo-common.cfg"
}

sb_clang_libstdcxx_line() {
	echo "@gentoo-libstdcxx-install.cfg"
}

sb_clang_cfg_without_line() {
	local cfg=$1 line=$2 tmp
	tmp=$(mktemp) || die
	grep -v -x -F "${line}" "${cfg}" > "${tmp}" || die
	mv "${tmp}" "${cfg}" || die
}

pkg_postinst() {
	local cfg line gcc_cfg
	line=$(sb_clang_libstdcxx_line)
	# An earlier revision appended this to the gcc-config file. Take it back.
	gcc_cfg="${EROOT}/etc/clang/gentoo-gcc-install.cfg"
	if [[ -f ${gcc_cfg} ]] && grep -q -x -F "${line}" "${gcc_cfg}"; then
		sb_clang_cfg_without_line "${gcc_cfg}" "${line}"
	fi
	cfg=$(sb_clang_common_cfg)
	if [[ ! -f ${cfg} ]]; then
		ewarn "${cfg} is missing. Install llvm-core/clang-common and re-emerge ${CATEGORY}/${PN} so Clang finds the libstdc++ headers."
		return
	fi
	if grep -q -x -F "${line}" "${cfg}"; then
		return
	fi
	printf '%s\n' "${line}" >> "${cfg}" || die
	einfo "Clang will use the libstdc++ headers via ${line}"
}

pkg_postrm() {
	# On an upgrade the old postrm runs after the new postinst.
	[[ -n ${REPLACED_BY_VERSION} ]] && return 0
	local cfg line
	cfg=$(sb_clang_common_cfg)
	line=$(sb_clang_libstdcxx_line)
	[[ -f ${cfg} ]] || return 0
	if grep -q -x -F "${line}" "${cfg}"; then
		sb_clang_cfg_without_line "${cfg}" "${line}"
	fi
}
