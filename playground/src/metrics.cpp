/*
 * src/metrics.cpp - scene hot-reload and metrics logging.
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
#include "metrics.h"
#include <QFileInfo>
#include <QFile>
#include <QDateTime>
#include <QTextStream>
static const char *LOG_PATH = "/home/root/playground/metrics.log";

static QString stripFileUrl(const QString &path) {
    QString p = path;
    if (p.startsWith("file://")) p = p.mid(7);
    return p;
}

Metrics::Metrics(QObject *parent) : QObject(parent) {}

QString Metrics::readScene(const QString &path) {
    QFile f(stripFileUrl(path));
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) return QString();
    return QString::fromUtf8(f.readAll());
}

double Metrics::fileMtime(const QString &path) {
    QFileInfo fi(stripFileUrl(path));
    return fi.exists() ? (double)fi.lastModified().toMSecsSinceEpoch() : 0.0;
}

bool Metrics::loadScene(const QString &name) {
    // sanitize to a bare filename (no path traversal), append .qml if absent
    QString n = name;
    n.replace('/', "").replace('\\', "").replace("..", "");
    if (!n.endsWith(".qml")) n += ".qml";
    const QString base = "/home/root/playground/scenes/";
    QFile src(base + n);
    if (!src.open(QIODevice::ReadOnly)) { logEvent("loadSceneError", n); return false; }
    const QByteArray data = src.readAll();
    src.close();
    QFile dst(base + "active.qml");
    if (!dst.open(QIODevice::WriteOnly | QIODevice::Truncate)) { logEvent("loadSceneError", "active.qml write"); return false; }
    dst.write(data);
    dst.close();
    logEvent("loadScene", n);
    return true;
}

void Metrics::logEvent(const QString &kind, const QString &detail) {
    QFile f(LOG_PATH);
    if (f.open(QIODevice::Append | QIODevice::Text)) {
        QString safe = detail; safe.replace('"', '\'').replace('\n', ' ');
        QTextStream ts(&f);
        ts << "{\"t\":" << QDateTime::currentMSecsSinceEpoch()
           << ",\"kind\":\"" << kind << "\",\"detail\":\"" << safe << "\"}\n";
    }
}
