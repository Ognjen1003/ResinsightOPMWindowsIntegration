// SPDX-License-Identifier: GPL-3.0-or-later

#include "CorefloodDeck.h"

#include <QFile>
#include <QJSEngine>
#include <QJSValue>
#include <QJsonDocument>

namespace
{
QString errorText(const QJSValue& error)
{
    return QString("Coreflood generator: %1 (line %2)")
        .arg(error.toString())
        .arg(error.property("lineNumber").toInt());
}

QJSValue loadModel(QJSEngine& engine, QStringList& errors)
{
    QFile source(":/opm-input/CorefloodModel.js");
    if (!source.open(QIODevice::ReadOnly))
    {
        errors << "Could not read the Coreflood generator.";
        return {};
    }
    const auto model = engine.evaluate(QString::fromUtf8(source.readAll()) + "\nCoreflood;", "CorefloodModel.js");
    if (model.isError())
    {
        errors << errorText(model);
        return {};
    }
    if (!model.isObject())
    {
        errors << "Could not initialize the Coreflood generator.";
        return {};
    }
    return model;
}

QJSValue parseValues(QJSEngine& engine, const QJsonObject& values)
{
    auto parse = engine.globalObject().property("JSON").property("parse");
    return parse.call({QString::fromUtf8(QJsonDocument(values).toJson(QJsonDocument::Compact))});
}
}

Input::RenderedDeck Input::renderCoreflood(const QJsonObject& values)
{
    RenderedDeck deck;
    QJSEngine engine;
    auto model = loadModel(engine, deck.errors);
    if (!deck.errors.isEmpty()) return deck;

    auto compile = model.property("compile");
    const auto result = compile.call({parseValues(engine, values)});
    if (result.isError())
    {
        deck.errors << errorText(result);
        return deck;
    }

    const auto errors = result.property("errors");
    for (int i = 0; i < errors.property("length").toInt(); ++i)
    {
        const auto error = errors.property(i);
        deck.errors << error.property("field").toString() + ": " + error.property("message").toString();
    }
    const auto warnings = result.property("warnings");
    for (int i = 0; i < warnings.property("length").toInt(); ++i)
        deck.diagnostics << "Warning: " + warnings.property(i).toString();

    if (deck.errors.isEmpty())
    {
        deck.text = result.property("deck").toString();
        if (deck.text.isEmpty() || result.property("deck").isNull())
        {
            deck.errors << "The Coreflood generator did not produce a deck.";
            return deck;
        }
        const auto grid = result.property("g");
        const auto schedule = result.property("t");
        deck.diagnostics.prepend(
            QString("%1 active / %2 logical cells; %3 cm³ pore volume; %4 report intervals.")
                .arg(grid.property("active").toInt())
                .arg(grid.property("n").toInt())
                .arg(grid.property("pore").toNumber(), 0, 'f', 3)
                .arg(schedule.property("count").toInt()));
    }
    return deck;
}

QJsonObject Input::corefloodPreset(bool literalLab)
{
    QJSEngine engine;
    QStringList errors;
    auto model = loadModel(engine, errors);
    if (!errors.isEmpty()) return {};
    const auto preset = model.property("preset").call({QString(literalLab ? "atm" : "bar")});
    if (preset.isError()) return {};
    return QJsonObject::fromVariantMap(preset.toVariant().toMap());
}
