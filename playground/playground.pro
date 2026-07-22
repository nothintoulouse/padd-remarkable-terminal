# playground.pro — qmake project for the PADD e-ink playground XOVI extension.
#
# Copyright (C) 2026 Brayden Toulouse.
# Licensed under the GNU General Public License version 2. See
# ../LICENSES/GPL-2.0.txt. This directory is GPL-2.0; the rest of the
# repository is MIT. See ./README.md.
#
# CHANGE NOTICE (GPL-2.0 section 2a): this file follows the XOVI extension
# build structure (https://github.com/asivery/xovi), which is closely
# comparable to that of rm-literm (https://github.com/asivery/rm-literm,
# GPL-2.0). It was CHANGED for this project on 2026-07-08: retargeted to the
# `playground` target with this project's own sources, headers and resources,
# and its xovigen invocation pointed at playground.xovi. Whether the structure
# was written from upstream documentation or adapted from an upstream template
# file could not be positively verified; GPL-2.0 is assumed as the
# conservative default rather than asserting a permissive licence.
#
# Build serially — `make -j` races the generated xovi.h.

QT = core gui qml quick
CONFIG -= app_bundle
MOC_DIR = .moc
OBJECTS_DIR = .obj
CONFIG += shared plugin no_plugin_name_prefix
TEMPLATE = lib
TARGET = playground
DEPENDPATH += .
INCLUDEPATH += .

xoviextension.target = xovi.c
xoviextension.commands = python3 $$(XOVI_REPO)/util/xovigen.py -o xovi.c -H xovi.h playground.xovi
xoviextension.depends = playground.xovi
QMAKE_EXTRA_TARGETS += xoviextension
PRE_TARGETDEPS += xovi.c

HEADERS += src/metrics.h
SOURCES += xovi.c src/xovibase.c src/entry.cpp src/metrics.cpp
RESOURCES += qml.qrc
