#!/bin/sh

set -eu

ARCH=$(uname -m)

# only remove packages that are actually installed, which python-* packages
# makepkg leaves behind depends on what the AUR packages we build need
_remove_pkgs() {
	for pkg do
		if pacman -Qq "$pkg" > /dev/null 2>&1; then
			pacman -Rdd --noconfirm "$pkg"
		fi
	done
}

echo "Installing package dependencies..."
echo "---------------------------------------------------------------"
pacman -Syu --needed --noconfirm \
	ffmpeg                     \
	kvantum                    \
	libva                      \
	libvdpau                   \
	lxqt-qtplugin              \
	pipewire                   \
	pipewire-jack              \
	pyside6                    \
	python                     \
	python-audioop-lts         \
	python-build               \
	python-chardet             \
	python-hatchling           \
	python-humanfriendly       \
	python-installer           \
	python-mutagen             \
	python-numpy               \
	python-opencv              \
	python-pillow              \
	python-pillow-heif         \
	python-pillow-jpegxl-plugin \
	python-py7zr               \
	python-pydantic            \
	python-pydub               \
	python-pygments            \
	python-rarfile             \
	python-requests            \
	python-semver              \
	python-send2trash          \
	python-sqlalchemy          \
	python-structlog           \
	python-toml                \
	python-typing_extensions   \
	python-ujson               \
	python-wcmatch             \
	python-wheel               \
	qt6-base                   \
	qt6-multimedia             \
	qt6-multimedia-ffmpeg      \
	qt6-svg                    \
	qt6-webengine              \
	qt6ct                      \
	ripgrep                    \
	unrar

echo "Rebuilding opencv with the FFmpeg backend..."
echo "---------------------------------------------------------------"
# Arch builds opencv without its FFmpeg videoio backend: the shipped
# libopencv_videoio has no libavcodec in its NEEDED entries and
# cv2.getBuildInformation() reports "FFMPEG: NO", so
# videoio_registry.hasBackend(cv2.CAP_FFMPEG) is False and the
# cv2.VideoCapture(path, cv2.CAP_FFMPEG) that upstream TagStudio hardcodes
# fails on every file. Video thumbnails are then never rendered and the preview
# pane cannot read the resolution of a video.
#
# Two more things go at the same time, because they are the bulk of the
# AppImage: Arch turns vtk and gstreamer on, which puts 157 MiB of libvtk*.so
# and 7 MiB of libgst*.so into the AppDir, and neither is used by TagStudio.
# The CUDA and Java targets are dropped as well, their tool chains are
# gigabytes and neither is shipped.
PRE_BUILD_CMDS=$(cat <<'EOF'
sed -i -e '/^  opencv-cuda$/d' -e '/^  python-opencv-cuda$/d' -e '/^  opencv-samples$/d' ./PKGBUILD
sed -i -e '/^  gst-plugins-base$/d' -e '/^  gst-plugins-base-libs$/d' -e '/^  gstreamer$/d' ./PKGBUILD
sed -i -e '/^  ant$/d' -e '/^  cuda$/d' -e '/^  cudnn$/d' -e '/^  java-environment$/d' ./PKGBUILD
sed -i -e '/^  vtk$/d' -e '/^    vtk$/d' ./PKGBUILD
sed -i '/^  # separate samples package$/d' ./PKGBUILD
sed -i -e "/^  'opencv-samples: samples'$/d" -e "/^  'vtk: for the viz module'$/d" ./PKGBUILD
sed -i '/# In general, we want to list all real archs/,/cmake --build build-cuda --verbose/d' ./PKGBUILD
sed -i '/^package_opencv-cuda() {/,/^}/d' ./PKGBUILD
sed -i '/^package_python-opencv-cuda() {/,/^}/d' ./PKGBUILD
sed -i '/^package_opencv-samples() {/,/^}/d' ./PKGBUILD
sed -i -e '/^  ln -sr "$pkgdir"\/usr\/share\/java\//d' -e '/^  ln -sr "$pkgdir"\/usr\/lib\/{libopencv_java/d' ./PKGBUILD
sed -i '/^  mv "$pkgdir"\/usr\/share\/opencv5\/samples "$srcdir"/d' ./PKGBUILD
sed -i -e '/-DBUILD_TESTS=OFF/a\    -DBUILD_JAVA=OFF' -e '/-DBUILD_TESTS=OFF/a\    -DBUILD_EXAMPLES=OFF' ./PKGBUILD
sed -i -e '/-DBUILD_EXAMPLES=ON/d' -e '/-DINSTALL_C_EXAMPLES=ON/d' -e '/-DINSTALL_PYTHON_EXAMPLES=ON/d' ./PKGBUILD
sed -i -e '/-DWITH_TBB=ON/a\    -DWITH_VTK=OFF' -e '/-DWITH_TBB=ON/a\    -DWITH_FFMPEG=ON' ./PKGBUILD
sed -i -e '/-DWITH_TBB=ON/a\    -DOPENCV_FFMPEG_SKIP_BUILD_CHECK=ON' -e '/-DWITH_TBB=ON/a\    -DWITH_GSTREAMER=OFF' ./PKGBUILD
EOF
)
export PRE_BUILD_CMDS
(
	cd /tmp
	make-aur-package --archlinux-pkg opencv
)
unset PRE_BUILD_CMDS
rm -rf /tmp/opencv

# fail loudly instead of silently shipping the same opencv we started with
if ! python -c 'import cv2, sys; sys.exit(0 if cv2.videoio_registry.hasBackend(cv2.CAP_FFMPEG) else 1)'; then
	echo "ERROR: the rebuilt opencv still has no FFmpeg videoio backend!"
	exit 1
fi

echo "Installing AUR dependencies..."
echo "---------------------------------------------------------------"
(
	cd /tmp
	make-aur-package python-rawpy
	make-aur-package python-srctools
	make-aur-package python-ffmpeg-python
)
rm -rf /tmp/python-rawpy /tmp/python-srctools /tmp/python-ffmpeg-python

echo "Building TagStudio..."
echo "---------------------------------------------------------------"
if [ "${DEVEL_RELEASE-}" = 1 ]; then
	git clone --depth 1 \
		https://github.com/TagStudioDev/TagStudio.git /tmp/TagStudio
	VERSION=$(date +%Y%m%d)-$(git -C /tmp/TagStudio rev-parse --short HEAD)
else
	TAG=$(curl -fsSI \
		https://github.com/TagStudioDev/TagStudio/releases/latest \
		| grep -i '^location:' | awk -F'/' '{print $NF}' | tr -d '\r')
	VERSION="${TAG#v}"
	git clone --depth 1 --branch "$TAG" \
		https://github.com/TagStudioDev/TagStudio.git /tmp/TagStudio
fi
echo "$VERSION" > ~/version

(
	cd /tmp/TagStudio
	# Disable built-in GitHub update check (AppImage uses self-updater.hook)
	sed -i 's|logger\.info("\[Core\] Checking for updates\.\.\.")|return None|' \
		src/tagstudio/core/ts_core.py
	sed -i 's|self\.check_for_update()|pass|' \
		src/tagstudio/qt/qt_driver.py
	# Arch python-opencv does not ship cv2.typing
	find src/tagstudio -name '*.py' -exec \
		sed -i 's|from cv2\.typing import MatLike|class MatLike: pass|' {} +

	python -m build --wheel --no-isolation --skip-dependency-check
	python -m installer dist/*.whl
	install -Dm644 src/tagstudio/resources/tagstudio.desktop \
		/usr/share/applications/tagstudio.desktop
	install -Dm644 src/tagstudio/resources/icon.png \
		/usr/share/icons/hicolor/512x512/apps/tagstudio.png
)
rm -rf /tmp/TagStudio

echo "Installing debloated packages..."
echo "---------------------------------------------------------------"
# ffmpeg-nano cannot be used here: it is built with --disable-programs, so it
# ships no ffmpeg nor ffprobe binary, with --disable-encoders and without
# libavfilter and libavdevice. TagStudio needs ffprobe to probe a file and
# ffmpeg to decode audio for the wave form thumbnails, which also needs the wav
# muxer and the pcm encoders
get-debloated-pkgs --add-common --prefer-nano ffmpeg-mini

echo "Removing GStreamer plugins..."
echo "---------------------------------------------------------------"
# TagStudio grabs video frames with OpenCV's FFmpeg backend
# (cv2.VideoCapture with cv2.CAP_FFMPEG) and decodes audio with the ffmpeg
# binary, it never loads a GStreamer plugin, so do not deploy any of them.
# The libraries opencv links against still get deployed, this is a guard in
# case something else in the dependency tree pulls GStreamer back in
_remove_pkgs \
	gst-plugins-base     \
	gst-plugins-good     \
	gst-plugins-bad      \
	gst-plugins-bad-libs \
	gst-plugins-ugly     \
	gst-libav

echo "Removing build time packages..."
echo "---------------------------------------------------------------"
# makepkg installs the build, test and documentation dependencies of the AUR
# packages above and never removes them, while quick-sharun deploys the whole
# of site-packages: sphinx (14 MiB), babel (32 MiB), mypy, cython, pytest,
# meson and imageio are all leftovers of these three builds
#
# this has to run after get-debloated-pkgs: ffmpeg-mini still lists vapoursynth
# as a dependency, so it would be installed right back
_remove_pkgs \
	cython                               \
	meson                                \
	meson-python                         \
	mypy                                 \
	python-ast-serialize                 \
	python-autocommand                   \
	python-babel                         \
	python-build                         \
	python-cffi                          \
	python-docutils                      \
	python-editables                     \
	python-hatchling                     \
	python-imageio                       \
	python-imagesize                     \
	python-iniconfig                     \
	python-installer                     \
	python-jaraco.classes                \
	python-jaraco.collections            \
	python-jaraco.context                \
	python-jaraco.functools              \
	python-jaraco.text                   \
	python-jinja                         \
	python-librt                         \
	python-markupsafe                    \
	python-more-itertools                \
	python-mypy_extensions               \
	python-orjson                        \
	python-pathspec                      \
	python-platformdirs                  \
	python-pluggy                        \
	python-pycparser                     \
	python-pyproject-hooks               \
	python-pyproject-metadata            \
	python-pytest                        \
	python-pytest-mock                   \
	python-pytz                          \
	python-roman-numerals-py             \
	python-setuptools                    \
	python-snowballstemmer               \
	python-sphinx                        \
	python-sphinx_rtd_theme              \
	python-sphinx-alabaster-theme        \
	python-sphinxcontrib-applehelp       \
	python-sphinxcontrib-devhelp         \
	python-sphinxcontrib-htmlhelp        \
	python-sphinxcontrib-jquery          \
	python-sphinxcontrib-jsmath          \
	python-sphinxcontrib-qthelp          \
	python-sphinxcontrib-serializinghtml \
	python-tomlkit                       \
	python-tqdm                          \
	python-trove-classifiers             \
	python-wheel                         \
	vapoursynth

# the VTK python bindings only come along with opencv's dependency on vtk and
# nothing in TagStudio imports them. The opencv rebuild above leaves vtk out
# entirely, this stays as a guard in case something pulls it back in
rm -rf /usr/lib/python*/site-packages/vtkmodules /usr/lib/python*/site-packages/vtk.py

echo "Removing unused PySide6 bindings..."
echo "---------------------------------------------------------------"
# pyside6 ships a binding for every Qt module and site-packages is deployed as
# a whole, TagStudio only imports QtCore, QtGui, QtWidgets, QtNetwork, QtSvg,
# QtPdf, QtMultimedia and QtMultimediaWidgets. The other 52 bindings (Qt3D,
# QtCharts, QtQuick, QtSql and so on) are 26 MiB that nothing imports
#
# the .pyi stubs next to them are left alone: they are 4.9 MiB unpacked but
# only 395 KiB once compressed, not worth the risk of breaking a runtime that
# inspects them
for pydir in /usr/lib/python*/site-packages/PySide6; do
	if [ ! -d "$pydir" ]; then
		continue
	fi
	(
		cd "$pydir"
		for mod in Qt*.cpython-*.so; do
			case "$mod" in
				QtCore.*|QtGui.*|QtWidgets.*|QtNetwork.*|QtSvg.*|QtPdf.*|QtMultimedia.*|QtMultimediaWidgets.*) : ;;
				*) rm -f "$mod" ;;
			esac
		done
	)
done
# ensurepip only exists to bootstrap pip, an AppImage never installs packages
rm -rf /usr/lib/python*/ensurepip

echo "Removing unused libheif plugins..."
echo "---------------------------------------------------------------"
# libheif ships one plugin per codec, the SVT-AV1 and rav1e ones only encode
# and TagStudio never writes a file, dropping them also drops the 5.2 MiB
# encoder library and the 2.9 MiB rav1e library they link against
rm -f /usr/lib/libheif/libheif-svtenc.so /usr/lib/libheif/libheif-rav1e.so
