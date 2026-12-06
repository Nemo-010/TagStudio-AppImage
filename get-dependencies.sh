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
get-debloated-pkgs --add-common --prefer-nano ffmpeg-mini

echo "Removing GStreamer plugins..."
echo "---------------------------------------------------------------"
# TagStudio grabs video frames with OpenCV's FFmpeg backend and decodes audio
# with the ffmpeg binary, it never loads a GStreamer plugin. The 'gstreamer'
# and 'gst-plugins-base-libs' packages have to stay because libopencv_videoio
# and libopencv_gapi link against their libraries, the plugins they ship are
# kept out of the AppDir by DEPLOY_GSTREAMER=0 in make-appimage.sh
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
# nothing in TagStudio imports them, the libvtk*.so libraries stay because
# libopencv_viz links against them
rm -rf /usr/lib/python*/site-packages/vtkmodules /usr/lib/python*/site-packages/vtk.py

echo "Removing unused PySide6 bindings..."
echo "---------------------------------------------------------------"
# pyside6 ships a binding for every Qt module and site-packages is deployed as
# a whole, TagStudio only imports QtCore, QtGui, QtWidgets, QtNetwork, QtSvg,
# QtPdf, QtMultimedia and QtMultimediaWidgets. The other bindings (Qt3D,
# QtCharts, QtWebEngine, QtQuick, QtSql and so on) are 31 MiB of dead weight,
# and the .pyi stubs next to them are only read by type checkers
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
		rm -f ./*.pyi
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
