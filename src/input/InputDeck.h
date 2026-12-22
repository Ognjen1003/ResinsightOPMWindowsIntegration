// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <QJsonObject>
#include <QStringList>

namespace Input
{
enum class ModelTemplate { BlackOil, Coreflood };

struct RenderedDeck
{
    QString text;
    QStringList errors;
    QString geometryFile;
    QStringList diagnostics;
};

QJsonObject manifest(ModelTemplate model = ModelTemplate::BlackOil);
QJsonObject defaults(const QJsonObject& schema);
QString valueText(const QJsonValue& value);
bool fieldVisible(const QJsonObject& field, const QJsonObject& values);
RenderedDeck render(const QJsonObject& schema, const QJsonObject& values);
QString writeDeck(const RenderedDeck& deck, const QString& fileName);
}
