#!/bin/sh

set -eu

ARCH=$(uname -m)
export ARCH
export OUTPATH=./dist
export ADD_HOOKS="self-updater.hook"
export UPINFO="gh-releases-zsync|${GITHUB_REPOSITORY%/*}|${GITHUB_REPOSITORY#*/}|latest|*$ARCH.AppImage.zsync"
export ICON=/usr/share/icons/hicolor/512x512/apps/tagstudio.png
export DESKTOP=/usr/share/applications/tagstudio.desktop
export STARTUPWMCLASS=tagstudio
export DEPLOY_PYTHON=1
export DEPLOY_QT=1
# TagStudio grabs video frames with OpenCV's FFmpeg backend and decodes audio
# with the ffmpeg binary, it never loads a GStreamer plugin, so do not deploy
# any of them. The opencv rebuild in get-dependencies.sh leaves GStreamer out
# entirely, this is a guard in case something else pulls it back in
export DEPLOY_GSTREAMER=0
# TagStudio only needs host GPU drivers, do not bundle Mesa or Vulkan
export USE_HOST_DRIVERS=1

# Deploy dependencies
# Qt and native Python extension libraries are passed explicitly because
# /usr/bin/tagstudio is a Python script
quick-sharun \
	/usr/bin/tagstudio                                            \
	/usr/bin/rg                                                   \
	/usr/bin/ffmpeg                                               \
	/usr/bin/ffprobe                                              \
	/usr/bin/unrar                                                \
	/usr/lib/libQt6Core.so*                                       \
	/usr/lib/libQt6Gui.so*                                        \
	/usr/lib/libQt6Multimedia.so*                                 \
	/usr/lib/libQt6MultimediaWidgets.so*                          \
	/usr/lib/libQt6Network.so*                                    \
	/usr/lib/libQt6Pdf.so*                                        \
	/usr/lib/libQt6Svg.so*                                        \
	/usr/lib/libQt6Widgets.so*                                    \
	/usr/lib/libpyside6.*.so*                                     \
	/usr/lib/libshiboken6.*.so*                                   \
	/usr/lib/python*/lib-dynload/_hashlib.*                       \
	/usr/lib/python*/lib-dynload/_ssl.*                           \
	/usr/lib/python*/site-packages/PySide6/QtCore.*.so            \
	/usr/lib/python*/site-packages/PySide6/QtGui.*.so             \
	/usr/lib/python*/site-packages/PySide6/QtMultimedia.*.so      \
	/usr/lib/python*/site-packages/PySide6/QtMultimediaWidgets.*.so \
	/usr/lib/python*/site-packages/PySide6/QtNetwork.*.so         \
	/usr/lib/python*/site-packages/PySide6/QtPdf.*.so             \
	/usr/lib/python*/site-packages/PySide6/QtSvg.*.so             \
	/usr/lib/python*/site-packages/PySide6/QtWidgets.*.so         \
	/usr/lib/python*/site-packages/_pillow_heif*.so*              \
	/usr/lib/python*/site-packages/pillow_jxl/*.so*               \
	/usr/lib/python*/site-packages/rawpy/*.so*                    \
	/usr/lib/python*/site-packages/cv2*.so*

# Turn AppDir into AppImage
quick-sharun --make-appimage

# Test the app for 12 seconds, if the test fails due to the app
# having issues running in the CI use --simple-test instead
quick-sharun --test ./dist/*.AppImage
