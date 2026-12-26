# Copyright 2026 David C. Manuelda a.k.a. StormByte
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Umbrella lockdown theme for GRUB"
HOMEPAGE="https://github.com/StormBytePP/StormByte.Repository"
SRC_URI=""

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="x86 amd64"

BDEPEND="
	media-fonts/dejavu
	sys-boot/grub[truetype]
"
RDEPEND="sys-boot/grub"

S="${WORKDIR}"

# /boot is only a separate filesystem when fstab says so. Installing into an
# unmounted mountpoint hides the theme once /boot is mounted later.
check_boot_mount() {
	local root=${EROOT%/}
	local fstab="${root}/etc/fstab"
	[[ -f ${fstab} ]] || return 0
	if grep -Eq '^[[:space:]]*[^#[:space:]]+[[:space:]]+/boot/?[[:space:]]' "${fstab}"; then
		mountpoint -q "${root}/boot" \
			|| die "/boot is listed in fstab but is not mounted"
	fi
}

pkg_pretend() {
	check_boot_mount
}

pkg_preinst() {
	check_boot_mount
}

src_compile() {
	local regular bold
	regular=$(find /usr/share/fonts -name DejaVuSans.ttf -print -quit) || die
	bold=$(find /usr/share/fonts -name DejaVuSans-Bold.ttf -print -quit) || die
	[[ -n ${regular} && -n ${bold} ]] || die "DejaVu Sans was not found"

	# grub-mkfont names the face "<family> <style> <size>" with no trailing
	# punctuation. Parsing -v output is fragile (it goes to stderr and the
	# wording is translated), so the theme uses that fixed name.
	grub-mkfont -s 16 -o "${WORKDIR}/font-16.pf2" "${regular}" || die "grub-mkfont failed"
	grub-mkfont -s 28 -o "${WORKDIR}/font-28.pf2" "${bold}" || die "grub-mkfont failed"

	sed \
		-e 's/@FONT16@/DejaVu Sans Regular 16/g' \
		-e 's/@FONT28@/DejaVu Sans Bold 28/g' \
		"${FILESDIR}/theme.txt.in" > "${WORKDIR}/theme.txt" || die
}

src_install() {
	insinto /boot/themes/lockdown
	doins "${FILESDIR}/background.png"
	doins "${FILESDIR}/center.png"
	doins "${FILESDIR}/tick.png"
	doins "${FILESDIR}"/select_*.png
	doins "${WORKDIR}/font-16.pf2"
	doins "${WORKDIR}/font-28.pf2"
	doins "${WORKDIR}/theme.txt"
}

pkg_postinst() {
	einfo "GRUB theme installed in /boot/themes/lockdown"
	einfo "Add this to /etc/default/grub, then regenerate grub.cfg:"
	einfo "  GRUB_THEME=\"/boot/themes/lockdown/theme.txt\""
}
