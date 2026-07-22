/*
 * src/entry.cpp - registers the Metrics singleton with the QML engine.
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
 * Original work for this project. GPL-2.0 because it forms part of this
 * directory; it is not derived from any upstream file.
 */
#include <QtQml>
#include "metrics.h"
extern "C" void registerQMLTypes()
{
    static Metrics *m = new Metrics();
    qmlRegisterSingletonInstance("Playground", 1, 0, "Metrics", m);
}
