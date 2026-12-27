CHECKREQS_DISK_BUILD="25G"
CHECKREQS_MEMORY="8G"

# clang/libc++ does not expose std::back_inserter without <iterator>.
# EAPI 8 applies these with eapply from src_prepare's default.
PATCHES=( "${FILESDIR}"/${P}-clang-iterator.patch )
