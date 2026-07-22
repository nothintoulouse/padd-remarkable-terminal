/*
 * src/xovibase.c - XOVI construction entry point.
 *
 * Part of the PADD e-ink playground.
 * Copyright (C) 2026 Brayden Toulouse.
 *
 * This program is free software; you can redistribute it and/or modify it
 * under the terms of the GNU General Public License version 2 as published
 * by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but
 * WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General
 * Public License for more details. See ../LICENSES/GPL-2.0.txt.
 *
 * CHANGE NOTICE (GPL-2.0 section 2a): this file follows the XOVI extension
 * entry-point pattern (https://github.com/asivery/xovi) and was CHANGED for
 * this project on 2026-07-08 to construct this extension's QML type
 * registration. Whether the pattern was written from upstream documentation
 * or adapted from an upstream template file could not be positively verified;
 * GPL-2.0 is assumed as the conservative default. See ./README.md.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stddef.h>
#include <stdio.h>
#include "xovi.h"
void registerQMLTypes();
void _xovi_construct(){
    registerQMLTypes();
}
