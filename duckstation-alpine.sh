#!/usr/bin/env sh

### /// duckstation-alpine.sh // ConzZah // 2026-12-23 05:50 ///

### doso ###
[ "$(id -u)" = "1000" ] && doso="doas" 

## determine $sd (script-directory)
sd="$(readlink -f "$0"| rev | cut -d '/' -f 2-| rev)"

## set $arch
arch="$(uname -m)"
case $arch in 
'aarch64') arch="arm64" ;;
'x86_64') arch="x64" ;;
'arm'*) arch="armhf"
esac

## if $arch is armhf, check if the cpu really has floating point support.
## NOTE: COMPILATION ON ARMHF MIGHT NOT SUCCEED, BE WARNED.
## also, cross-compilation is not yet implemented and idk if i ever will do that tbh.
[ "$arch" = "armhf" ] && {
! grep -q 'vfp.*' "/proc/cpuinfo" && \
printf '\n%s\n\n' "--> ERROR YOUR CPU DOESN'T HAVE FLOATING POINT SUPPORT." && exit 1
}

## check if we have internet.
## TODO: implement '--offline' option
! ping -c 1 'github.com' >/dev/null 2>&1 && \
printf '\n%s\n\n' "--> CONNECT TO THE INTERNET AND TRY AGAIN." && exit 1

## install essential deps
$doso apk upgrade -U
$doso apk add git \
7zip \
ffmpeg-dev \
autoconf \
automake \
pkgconf \
libtool \
gtk+3.0-dev \
pipewire-dev \
pulseaudio-dev \
wayland-dev \
wayland-libs-egl \
glfw-dev \
zlib-dev \
dbus-dev \
bash \
curl \
curl-dev \
build-base \
cmake \
clang \
nasm \
samurai \
llvm \
lld \
libinput-dev \
libxcb-dev \
xcb-util-dev \
xcb-imdkit-dev \
xcb-util-wm-dev \
xcb-util-cursor-dev \
xcb-util-xrm-dev \
xcb-util-errors-dev \
xcb-util-image-dev \
xcb-util-keysyms-dev \
xcb-util-renderutil-dev \
libxkbcommon-dev \
libxext-dev \
perl-utils \
alsa-lib-dev \
alsa-utils-udev \
libxscrnsaver-dev \
libdecor-dev \
openssl-dev \
extra-cmake-modules

## create builddir
builddir="${HOME}/duckstation-builddir"
mkdir -p "${builddir}/alpine-patches"

## check if we have 'duckstation-alpine-patches.tar.gz' and copy it
[ ! -f "${sd}/duckstation-alpine-patches.tar.gz" ] && \
curl -sLo "duckstation-alpine-patches.tar.gz" "https://github.com/ConzZah/duckstation-alpine/raw/refs/heads/main/duckstation-alpine-patches.tar.gz"
[ -f "${sd}/duckstation-alpine-patches.tar.gz" ] && \
cp -f "${sd}/duckstation-alpine-patches.tar.gz" "${builddir}/alpine-patches" || exit 1

## change to build directory
cd "${builddir}" || exit 1

## clone duckstation
git clone "https://github.com/stenzek/duckstation"

## make sure dep dir exists
mkdir -p "${builddir}/duckstation/dep/prebuilt/linux-$arch"


init () {
## apply alpine-specific patches 
apply_duckstation_patches

## if the build fails, the deps are most likely missing, so retry here
build_duckstation || build_duckstation_deps && build_duckstation && package_duckstation && exit 0 || exit 1
}


apply_duckstation_patches () {
## apply patches
## (i hate ai but it was necessary, this is why i can't be proud about this project)
[ ! -f "${builddir}/alpine-patches/duckstation-alpine-patches.tar.gz" ] &&  exit 1
tar xf "${builddir}/alpine-patches/duckstation-alpine-patches.tar.gz" -C "${builddir}/alpine-patches" || exit 1
patch -N "duckstation/src/duckstation-qt/autoupdaterdialog.cpp" < "${builddir}/alpine-patches/src/duckstation-qt/autoupdaterdialog.cpp.patch"
patch -N "duckstation/src/util/page_fault_handler.cpp" < "${builddir}/alpine-patches/src/util/page_fault_handler.cpp.patch"
patch -N "duckstation/src/common/threading.cpp" < "${builddir}/alpine-patches/src/common/threading.cpp.patch"
patch -N "duckstation/src/common/threading.h" < "${builddir}/alpine-patches/src/common/threading.h.patch"
}


build_duckstation_deps () {
## build libbacktrace (alpine-exclusive)
git clone "https://github.com/ianlancetaylor/libbacktrace"
cd libbacktrace || exit 1
CONFIG_SHELL=/bin/bash SHELL=/bin/bash ./configure && \
make clean && make && $doso make install
cd ..  || exit 1

## build libexecinfo (alpine-exclusive)
git clone "https://github.com/conzzah/libexecinfo"
cd "libexecinfo" || exit 1
make clean && make && $doso make install && \
cd .. || exit 1

## build duckstation deps
[ ! -d "dependencies" ] && git clone "https://github.com/duckstation/dependencies"
cd "dependencies" || exit 1
git pull
cd .. || exit 1
bash -x "dependencies/build-dependencies-linux.sh" "${builddir}/duckstation/dep/prebuilt/linux-$arch" || exit 1
return 0
}


build_duckstation () {
## build duckstation
cd "${builddir}/duckstation" || exit 1
git pull

## NOTE: on alpine, we need to get HOST_CACHE_LINE_SIZE via '/sys/devices/system/cpu/cpu0/cache/index0/coherency_line_size'
[ -d "build" ] && rm -rf "build"
cmake -B build \
-DCMAKE_BUILD_TYPE=Release \
-DCMAKE_C_COMPILER=clang \
-DCMAKE_CXX_COMPILER=clang++ \
-DCMAKE_EXE_LINKER_FLAGS_INIT="-fuse-ld=lld" \
-DCMAKE_MODULE_LINKER_FLAGS_INIT="-fuse-ld=lld" \
-DCMAKE_SHARED_LINKER_FLAGS_INIT="-fuse-ld=lld" \
-DHOST_CACHE_LINE_SIZE="$(cat '/sys/devices/system/cpu/cpu0/cache/index0/coherency_line_size')" \
-G Ninja && \
ninja -C build && \
package_duckstation || return 1
}


package_duckstation () {
## package duckstation
duckstation_out="duckstation-alpine-$(date +"%Y-%m-%d")-$(uname -m)"
mkdir -p "$duckstation_out/duckstation/dep/prebuilt"
mkdir -p "$duckstation_out/duckstation/build/bin"
mkdir -p "$duckstation_out/usr/local/include"
mkdir -p "$duckstation_out/usr/local/lib"
mkdir -p "$duckstation_out/usr/include"
mkdir -p "$duckstation_out/usr/lib"
curl -sLo "$duckstation_out/duckstation/duckstation.svg" \
"https://duckstation.org/assets/img/duck.svg"

## copy libraries

## libexecinfo
cp -f "/usr/lib/libexecinfo.a" "$duckstation_out/usr/lib/"
cp -f "/usr/lib/libexecinfo.so" "$duckstation_out/usr/lib/"
cp -f "/usr/lib/libexecinfo.so.1" "$duckstation_out/usr/lib/"
cp -f "/usr/include/execinfo.h" "$duckstation_out/usr/include/execinfo.h"
cp -f "/usr/include/stacktraverse.h" "$duckstation_out/usr/include/stacktraverse.h"

## libbacktrace
cp -f "/usr/local/lib/libbacktrace.a" "$duckstation_out/usr/local/lib/libbacktrace.a"
cp -f "/usr/local/lib/libbacktrace.la" "$duckstation_out/usr/local/lib/libbacktrace.la"
cp -f "/usr/local/include/backtrace.h" "$duckstation_out/usr/local/include/backtrace.h"
cp -f "/usr/local/include/backtrace-supported.h" "$duckstation_out/usr/local/include/backtrace-supported.h"

## copy duckstation
cp -r "build/bin/"* "$duckstation_out/duckstation/build/bin/"
cp -r "dep/prebuilt/"* "$duckstation_out/duckstation/dep/prebuilt/"

## WRITE INSTALL SCRIPT ##
echo '#!/usr/bin/env sh

## doso ##
[ "$(id -u)" = "1000" ] && doso="doas"

## install desktop icon
mkdir -p "$HOME/.config"
mkdir -p "$HOME/Desktop"
[ -f "duckstation/duckstation.svg" ] && \
cp -f "duckstation/duckstation.svg" "$HOME/.config/duckstation.svg"

## copy libraries
[ -d "usr" ] && $doso cp -rf usr /

## copy duckstation to /usr/local/bin
[ -d "duckstation" ] && $doso cp -rf "duckstation/" "/usr/local/bin/"

## install desktop entry
echo "[Desktop Entry]
Version=1.0
Type=Application
Exec=/usr/local/bin/duckstation/build/bin/duckstation-qt
StartupNotify=true
Terminal=false
Name=duckstation-qt
Icon=$HOME/.config/duckstation.svg
Comment=duckstation for alpine
" > "$HOME/Desktop/duckstation-qt.desktop"
exit
' > "$duckstation_out/install.sh"

XZ_OPT='-9' tar cJvf "$duckstation_out.tar.xz" "$duckstation_out"
rm -rf "$duckstation_out"
mv "$duckstation_out.tar.xz" "${builddir}/"
exit 0
}


### LAUNCH ###
init
