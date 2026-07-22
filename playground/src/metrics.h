/*
 * src/metrics.h - Metrics singleton interface.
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
#ifndef PLAYGROUND_METRICS_H
#define PLAYGROUND_METRICS_H
#include <QObject>
#include <QString>
class Metrics : public QObject {
    Q_OBJECT
public:
    explicit Metrics(QObject *parent = nullptr);
    // Return the text content of a scene file (accepts a plain path or file:// URL).
    // Empty string if unreadable. Used by the shell to hot-reload via Qt.createQmlObject,
    // which bypasses QML's component-URL cache (the reason Loader.source reload fails).
    Q_INVOKABLE QString readScene(const QString &path);
    Q_INVOKABLE double fileMtime(const QString &path);
    Q_INVOKABLE void logEvent(const QString &kind, const QString &detail);
    // Copy scenes/<name>.qml -> scenes/active.qml so the shell hot-reloads it.
    // Lets an on-device index menu switch tests by touch (no Mac needed). Returns
    // false if <name>.qml is missing/unreadable. `name` is sanitized to a basename.
    Q_INVOKABLE bool loadScene(const QString &name);
};
#endif
